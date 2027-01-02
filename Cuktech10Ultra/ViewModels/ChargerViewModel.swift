import Combine
import Foundation
import SwiftUI

public struct PowerSample: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let timestamp: Date
    public let totalW: Double
    public let c1W: Double
    public let c2W: Double
    public let c3W: Double
    public let aW: Double
}

public enum ConnectionPhase: Equatable {
    case disconnected
    case connecting(String)
    case connected
    case error(String)

    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    public var isBusy: Bool {
        if case .connecting = self { return true }
        return false
    }
}

@MainActor
public final class ChargerViewModel: ObservableObject {
    @Published public var state = ChargerState()
    @Published public var phase: ConnectionPhase = .disconnected
    @Published public var powerHistory: [PowerSample] = []

    // Saved configuration
    @Published public var profile: SavedChargerProfile
    @Published public var bleTokenHex: String

    // BLE Scanning
    @Published public var discoveredChargers: [DiscoveredCharger] = []
    @Published public var isScanning: Bool = false
    @Published public var scanError: String?

    // UI Feedback & App Preferences
    @Published public var statusToast: String?
    @Published public var isPerformingCommand: Bool = false
    @Published public var appLanguage: AppLanguage {
        didSet {
            ChargerStorage.shared.saveAppLanguage(appLanguage)
        }
    }
    @Published public var appAppearance: AppAppearance {
        didSet {
            ChargerStorage.shared.saveAppAppearance(appAppearance)
        }
    }
    @Published public var appUIStyle: AppUIStyle {
        didSet {
            ChargerStorage.shared.saveAppUIStyle(appUIStyle)
        }
    }
    @Published public var autoConnectOnLaunch: Bool {
        didSet {
            ChargerStorage.shared.saveAutoConnectOnLaunch(autoConnectOnLaunch)
        }
    }

    private var client: CuktechUltraClient?
    private let scanner = CuktechBLEScanner()
    private var pollTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var connectTask: Task<Void, Never>?
    private var foregroundCheckTask: Task<Void, Never>?
    private var connectionCancelled: Bool = false
    private var isAppInForeground: Bool = true
    private var didEnterBackground: Bool = false
    private var lastAutoConnectAt: Date?

    private let maxHistorySamples = 60 // ~2.5-3 minutes of live rolling history

    public init() {
        self.profile = ChargerStorage.shared.loadProfile()
        self.bleTokenHex = ChargerStorage.shared.loadBLEToken()
        self.appLanguage = ChargerStorage.shared.loadAppLanguage()
        self.appAppearance = ChargerStorage.shared.loadAppAppearance()
        self.appUIStyle = ChargerStorage.shared.loadAppUIStyle()
        self.autoConnectOnLaunch = ChargerStorage.shared.loadAutoConnectOnLaunch()
    }

    public var displayChargerName: String {
        let trimmed = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "CUKTECH 10 Ultra" : trimmed
    }

    public var hasConfiguredToken: Bool {
        let cleaned = bleTokenHex.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.count == 24 || cleaned.count == 32
    }

    private func t(_ vi: String, en: String) -> String {
        appLanguage.text(vi, en: en)
    }

    // MARK: - Persistence

    public func renameCharger(_ newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.name = trimmed.isEmpty ? "CUKTECH 10 Ultra" : trimmed
        ChargerStorage.shared.saveProfile(profile)
        showToast(t("Đã đổi tên thành \(profile.name)", en: "Renamed to \(profile.name)"))
    }

    public func saveCredentials(name: String? = nil, mac: String, token: String, peripheralUUID: String? = nil, model: String? = nil, silent: Bool = false) {
        if let name {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                profile.name = trimmed
            }
        }
        profile.mac = mac.isEmpty ? "" : CuktechCodec.normalizeMAC(mac)
        if let peripheralUUID { profile.peripheralUUID = peripheralUUID }
        if let model, !model.isEmpty { profile.model = model }
        bleTokenHex = token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        ChargerStorage.shared.saveProfile(profile)
        ChargerStorage.shared.saveBLEToken(bleTokenHex)
        if !silent {
            showToast(t("Đã lưu cấu hình kết nối", en: "Connection settings saved"))
        }
    }

    public func importFromCloudDevice(_ device: CloudDeviceInfo) {
        let hasCustomName = !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            profile.name != "CUKTECH 10 Ultra"
        saveCredentials(
            name: hasCustomName ? profile.name : device.name,
            mac: device.mac,
            token: device.bestBLEToken,
            peripheralUUID: "",
            model: device.model
        )
    }

    public func prepareForOfflinePairing() async {
        stopScan()
        connectionCancelled = true
        connectTask?.cancel()
        connectTask = nil
        foregroundCheckTask?.cancel()
        foregroundCheckTask = nil
        await disconnectInternal()
        phase = .disconnected
    }

    public func importFromOfflinePairing(_ result: OfflinePairingResult, autoConnect: Bool) {
        let resolvedMAC = result.mac ?? profile.mac
        let resolvedUUID = result.peripheralUUID?.uuidString ?? profile.peripheralUUID
        saveCredentials(
            name: displayChargerName,
            mac: resolvedMAC,
            token: result.tokenHex,
            peripheralUUID: resolvedUUID,
            model: profile.model,
            silent: autoConnect
        )
        if autoConnect {
            connectRealDevice(isAuto: false)
        }
    }

    public func clearSavedCredentials() {
        ChargerStorage.shared.clearProfile()
        ChargerStorage.shared.deleteBLEToken()
        profile = SavedChargerProfile()
        bleTokenHex = ""
        showToast(t("Đã xóa thông tin kết nối đã lưu", en: "Cleared saved connection info"))
    }

    // MARK: - BLE Scanning

    public func startScan() {
        connectTask?.cancel()
        connectTask = nil
        foregroundCheckTask?.cancel()
        foregroundCheckTask = nil
        scanError = nil
        isScanning = true
        Task {
            do {
                try await scanner.startScanning { [weak self] items in
                    Task { @MainActor in
                        self?.discoveredChargers = items
                    }
                }
            } catch {
                self.scanError = error.localizedDescription
                self.isScanning = false
            }
        }
    }

    public func stopScan() {
        scanner.stopScanning()
        isScanning = false
    }

    public func selectDiscoveredCharger(_ item: DiscoveredCharger) {
        profile.peripheralUUID = item.id.uuidString
        if let mac = item.mac, !mac.isEmpty {
            profile.mac = mac
        }
        let hasCustomName = !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            profile.name != "CUKTECH 10 Ultra"
        if !hasCustomName, !item.name.isEmpty {
            profile.name = item.name
        }
        ChargerStorage.shared.saveProfile(profile)
        stopScan()
        showToast(t("Đã chọn \(item.name)", en: "Selected \(item.name)"))
    }

    // MARK: - App Lifecycle & Opt-In Auto-Connect

    public func handleScenePhaseChange(_ newPhase: ScenePhase) {
        switch newPhase {
        case .background:
            isAppInForeground = false
            didEnterBackground = true
            connectionCancelled = false
            foregroundCheckTask?.cancel()
            foregroundCheckTask = nil

        case .inactive:
            break

        case .active:
            isAppInForeground = true
            let cameFromBackground = didEnterBackground
            didEnterBackground = false

            guard autoConnectOnLaunch else { return }

            foregroundCheckTask?.cancel()
            foregroundCheckTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled, let self else { return }
                guard self.autoConnectOnLaunch, self.hasConfiguredToken, !self.isScanning, !self.connectionCancelled else { return }

                if self.phase.isConnected, let activeClient = self.client {
                    let linkAlive = await activeClient.isConnected
                    if !linkAlive {
                        await self.disconnectInternal()
                        self.phase = .disconnected
                        self.connectRealDevice(isAuto: true)
                    } else if cameFromBackground {
                        do {
                            _ = try await activeClient.refreshTelemetry()
                            _ = try await activeClient.refreshTimers()
                        } catch {
                            guard !Task.isCancelled, !self.connectionCancelled, self.autoConnectOnLaunch else { return }
                            await self.disconnectInternal()
                            self.phase = .disconnected
                            self.connectRealDevice(isAuto: true)
                        }
                    }
                } else if !self.phase.isBusy {
                    self.connectRealDevice(isAuto: true)
                }
            }

        @unknown default:
            break
        }
    }

    // MARK: - Connection Lifecycle

    public func connectRealDevice(isAuto: Bool = false) {
        guard hasConfiguredToken else {
            guard !isAuto else { return }
            let msg = t(
                "Vui lòng đăng nhập Mi Home hoặc nhập mã kết nối (24 ký tự) trong tab Thiết bị trước khi kết nối.",
                en: "Please sign in to Mi Home or enter your 24-character pairing key in the Device tab before connecting."
            )
            phase = .error(msg)
            showToast(t("Chưa có mã kết nối hợp lệ", en: "Valid pairing key required"))
            return
        }

        if isAuto {
            guard autoConnectOnLaunch, !isScanning, !phase.isConnected, !phase.isBusy, !connectionCancelled else { return }
            if let last = lastAutoConnectAt, Date().timeIntervalSince(last) < 3.0 {
                return
            }
            lastAutoConnectAt = Date()
        } else {
            connectionCancelled = false
            foregroundCheckTask?.cancel()
            foregroundCheckTask = nil
        }

        stopScan()
        connectTask?.cancel()
        connectTask = Task { [weak self] in
            guard let self else { return }
            await self.disconnectInternal()
            guard !Task.isCancelled else { return }

            if isAuto {
                self.phase = .connecting(self.t("Đang tự động kết nối củ sạc...", en: "Auto-connecting to charger..."))
            } else {
                self.phase = .connecting(self.t("Đang tìm và xác thực củ sạc...", en: "Searching & authenticating charger..."))
                self.showToast(self.t("Đang kết nối tới \(self.displayChargerName)...", en: "Connecting to \(self.displayChargerName)..."))
            }

            do {
                let uuid = UUID(uuidString: self.profile.peripheralUUID)
                let transport = CoreBluetoothTransport(
                    peripheralID: uuid,
                    mac: self.profile.mac.isEmpty ? nil : self.profile.mac,
                    scanTimeout: isAuto ? 6.0 : 12.0
                )
                let newClient = try CuktechUltraClient(
                    transport: transport,
                    tokenHex: self.bleTokenHex,
                    requestTimeout: isAuto ? 7.0 : 10.0
                )
                await self.attachAndConnect(newClient, isAuto: isAuto)
            } catch {
                guard !Task.isCancelled, !self.connectionCancelled else {
                    self.phase = .disconnected
                    return
                }
                if isAuto {
                    self.phase = .disconnected
                } else {
                    self.phase = .error(error.localizedDescription)
                    self.showToast(self.t("Kết nối thất bại", en: "Connection failed"))
                }
            }
        }
    }

    public func cancelConnection() {
        connectionCancelled = true
        connectTask?.cancel()
        connectTask = nil
        foregroundCheckTask?.cancel()
        foregroundCheckTask = nil
        Task {
            await disconnectInternal()
            phase = .disconnected
            showToast(t("Đã huỷ kết nối củ sạc", en: "Connection cancelled"))
        }
    }

    public func disconnect() {
        connectionCancelled = true
        connectTask?.cancel()
        connectTask = nil
        foregroundCheckTask?.cancel()
        foregroundCheckTask = nil
        Task {
            await disconnectInternal()
            phase = .disconnected
            showToast(t("Đã ngắt kết nối củ sạc", en: "Disconnected from charger"))
        }
    }

    private func attachAndConnect(_ newClient: CuktechUltraClient, isAuto: Bool) async {
        self.client = newClient
        await newClient.setHandlers(
            onStateUpdate: { [weak self] updated in
                Task { @MainActor in
                    self?.applyIncomingState(updated)
                }
            },
            onDisconnect: { [weak self] in
                Task { @MainActor in
                    self?.handleUnexpectedDisconnect()
                }
            }
        )

        do {
            let initialState = try await newClient.connect(fetchInitialState: true)
            guard !Task.isCancelled, !connectionCancelled else {
                await newClient.disconnect()
                if self.client === newClient { self.client = nil }
                return
            }
            if let resolvedID = await newClient.resolvedPeripheralID {
                profile.peripheralUUID = resolvedID.uuidString
                ChargerStorage.shared.saveProfile(profile)
            }
            applyIncomingState(initialState)
            phase = .connected
            showToast(t("Đã kết nối thành công với \(displayChargerName)", en: "Connected to \(displayChargerName)"))
            startBackgroundPolling()
        } catch {
            await newClient.disconnect()
            if self.client === newClient {
                self.client = nil
            }
            guard !Task.isCancelled, !connectionCancelled else {
                phase = .disconnected
                return
            }
            if isAuto {
                phase = .disconnected
            } else {
                phase = .error(error.localizedDescription)
                showToast(t("Không thể kết nối: \(error.localizedDescription)", en: "Connection error: \(error.localizedDescription)"))
            }
        }
    }

    private func disconnectInternal() async {
        pollTask?.cancel()
        pollTask = nil
        if let existing = client {
            await existing.disconnect()
        }
        client = nil
        state = ChargerState()
        powerHistory.removeAll()
    }

    private func handleUnexpectedDisconnect() {
        pollTask?.cancel()
        pollTask = nil
        client = nil
        state = ChargerState()
        powerHistory.removeAll()

        if connectionCancelled {
            phase = .disconnected
            return
        }

        if !isAppInForeground && autoConnectOnLaunch {
            phase = .disconnected
            return
        }

        phase = .error(t("Mất kết nối Bluetooth với củ sạc. Nhấn Kết nối lại.", en: "Bluetooth connection lost. Tap Connect again."))
    }

    private func applyIncomingState(_ updated: ChargerState) {
        if self.state != updated {
            self.state = updated
        }
        guard updated.connected else { return }

        let now = Date()
        let shouldAppend: Bool
        if let last = powerHistory.last {
            let elapsed = now.timeIntervalSince(last.timestamp)
            let powerDelta = abs(updated.totalPowerW - last.totalW)
            shouldAppend = elapsed >= 2.5 || powerDelta >= 0.2
        } else {
            shouldAppend = true
        }

        if shouldAppend {
            let sample = PowerSample(
                timestamp: now,
                totalW: updated.totalPowerW,
                c1W: updated.ports[.c1]?.powerW ?? 0,
                c2W: updated.ports[.c2]?.powerW ?? 0,
                c3W: updated.ports[.c3]?.powerW ?? 0,
                aW: updated.ports[.a]?.powerW ?? 0
            )
            powerHistory.append(sample)
            if powerHistory.count > maxHistorySamples {
                powerHistory.removeFirst(powerHistory.count - maxHistorySamples)
            }
        }
    }

    /// Background telemetry refresh so Port C3 & Port A stay live alongside C1/C2 auto-push,
    /// and periodically refreshes active port countdown timers every 15 seconds.
    private func startBackgroundPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard !Task.isCancelled else { break }
                guard let self else { break }
                guard self.phase.isConnected, let activeClient = self.client else { continue }
                tick += 1
                _ = try? await activeClient.refreshTelemetry()
                if tick % 5 == 0 {
                    _ = try? await activeClient.refreshTimers()
                }
            }
        }
    }

    // MARK: - Charger Commands

    public func setSceneMode(_ mode: SceneMode) {
        let modeTitle = mode.title(in: appLanguage)
        runCommand(successMessage: t("Chế độ: \(modeTitle)", en: "Mode: \(modeTitle)")) { client in
            try await client.setSceneMode(mode)
        }
    }

    public func setPortEnabled(_ port: ChargerPort, enabled: Bool) {
        let portName = port.displayName(in: appLanguage)
        let status = enabled ? t("Đã bật", en: "On") : t("Đã tắt", en: "Off")
        runCommand(successMessage: "\(portName): \(status)") { client in
            try await client.setPortEnabled(port, enabled: enabled)
        }
    }

    public func setPortTimer(_ port: ChargerPort, minutes: Int) {
        let portName = port.displayName(in: appLanguage)
        let msg = minutes == 0
            ? t("Đã tắt hẹn giờ \(portName)", en: "Cleared timer for \(portName)")
            : t(
                "Hẹn tắt \(portName) sau \(CuktechCodec.formatTimerVerbose(minutes, in: .vietnamese))",
                en: "\(portName) turns off in \(CuktechCodec.formatTimerVerbose(minutes, in: .english))"
            )
        runCommand(successMessage: msg) { client in
            try await client.setPortTimer(port, minutes: minutes)
        }
    }

    public func setUSBAAlwaysOn(_ enabled: Bool) {
        let msg = enabled
            ? t("Sạc nhỏ giọt: Bật (4 giờ)", en: "Trickle Charging: On (4h)")
            : t("Sạc nhỏ giọt: Tắt", en: "Trickle Charging: Off")
        runCommand(successMessage: msg) { client in
            try await client.setUSBAAlwaysOn(enabled)
        }
    }

    public func setScreenTimeout(_ timeout: ScreenTimeout) {
        let title = timeout.title(in: appLanguage)
        runCommand(successMessage: t("Thời gian sáng màn hình: \(title)", en: "Screen on time: \(title)")) { client in
            try await client.setScreenTimeout(timeout)
        }
    }

    public func setScreenLanguage(_ language: ScreenLanguage) {
        let title = language.title(in: appLanguage)
        runCommand(successMessage: t("Ngôn ngữ màn hình: \(title)", en: "Screen language: \(title)")) { client in
            try await client.setScreenLanguage(language)
        }
    }

    public func setScreenOffWhileIdle(_ enabled: Bool) {
        let status = enabled ? t("Bật", en: "On") : t("Tắt", en: "Off")
        runCommand(successMessage: t("Tự tắt sau 5 phút không tải: \(status)", en: "Auto Screen Off: \(status)")) { client in
            try await client.setScreenOffWhileIdle(enabled)
        }
    }

    public func setScreenDirectionLock(_ locked: Bool) {
        let status = locked ? t("Bật", en: "On") : t("Tắt", en: "Off")
        runCommand(successMessage: t("Khóa xoay màn hình: \(status)", en: "Screen Lock: \(status)")) { client in
            try await client.setScreenDirectionLock(locked)
        }
    }

    public func updateProtocolV1(_ transform: @escaping (inout LegacyProtocolSwitches) -> Void) {
        var next = state.protocolV1
        transform(&next)
        runCommand(successMessage: t("Đã cập nhật giao thức sạc", en: "Updated fast-charge protocols")) { client in
            try await client.setProtocolSwitchesV1(next)
        }
    }

    public func updateProtocolV2(_ transform: @escaping (inout ExtendedProtocolSwitches) -> Void) {
        var next = state.protocolV2
        transform(&next)
        runCommand(successMessage: t("Đã cập nhật giao thức sạc theo cổng", en: "Updated per-port protocols")) { client in
            try await client.setProtocolSwitchesV2(next)
        }
    }

    public func resetFactorySettings() {
        runCommand(successMessage: t("Đã khôi phục cài đặt mặc định", en: "Factory settings restored")) { client in
            try await client.resetFactorySettings()
        }
    }

    private func runCommand(
        successMessage: String,
        action: @escaping (CuktechUltraClient) async throws -> Void
    ) {
        guard let activeClient = client, phase.isConnected else {
            showToast(t("Chưa kết nối tới củ sạc", en: "Not connected to charger"))
            return
        }
        isPerformingCommand = true
        Task {
            defer { self.isPerformingCommand = false }
            do {
                try await action(activeClient)
                self.showToast(successMessage)
            } catch {
                self.showToast(t("Lỗi: \(error.localizedDescription)", en: "Error: \(error.localizedDescription)"))
            }
        }
    }

    public func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            statusToast = message
        }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                self.statusToast = nil
            }
        }
    }
}
