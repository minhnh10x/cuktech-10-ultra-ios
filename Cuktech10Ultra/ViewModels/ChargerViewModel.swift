import Combine
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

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
    @Published public var autoPollEnabled: Bool = true
    @Published public var keepScreenAwake: Bool {
        didSet {
            ChargerStorage.shared.saveKeepScreenAwake(keepScreenAwake)
            applyScreenAwakePolicy()
            showToast(keepScreenAwake ? "Đã bật giữ màn hình luôn sáng" : "Đã tắt giữ màn hình luôn sáng")
        }
    }

    private var client: CuktechUltraClient?
    private let scanner = CuktechBLEScanner()
    private var pollTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    private let maxHistorySamples = 90 // ~3-4 minutes of live rolling history

    public init() {
        self.profile = ChargerStorage.shared.loadProfile()
        self.bleTokenHex = ChargerStorage.shared.loadBLEToken()
        self.keepScreenAwake = ChargerStorage.shared.loadKeepScreenAwake()
        applyScreenAwakePolicy()
    }

    public var displayChargerName: String {
        let trimmed = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "CUKTECH 10 Ultra" : trimmed
    }

    public var hasConfiguredToken: Bool {
        let cleaned = bleTokenHex.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.count == 24 || cleaned.count == 32
    }

    public func applyScreenAwakePolicy() {
        #if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = keepScreenAwake
        #endif
    }

    // MARK: - Persistence

    public func renameCharger(_ newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.name = trimmed.isEmpty ? "CUKTECH 10 Ultra" : trimmed
        ChargerStorage.shared.saveProfile(profile)
        showToast("Đã đổi tên thành \(profile.name)")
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
            showToast("Đã lưu thông tin củ sạc vào Keychain")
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

    public func clearSavedCredentials() {
        ChargerStorage.shared.clearProfile()
        ChargerStorage.shared.deleteBLEToken()
        profile = SavedChargerProfile()
        bleTokenHex = ""
        showToast("Đã xóa dữ liệu đã lưu")
    }

    // MARK: - BLE Scanning

    public func startScan() {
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
        showToast("Đã chọn \(item.name)")
    }

    // MARK: - Connection Lifecycle

    public func connectRealDevice() {
        guard hasConfiguredToken else {
            let msg = "Vui lòng nhập hoặc lấy BLE Token (24 ký tự hex) trong tab Thiết bị trước khi kết nối."
            phase = .error(msg)
            showToast("Chưa có BLE Token hợp lệ")
            return
        }
        stopScan()
        Task {
            await disconnectInternal()
            phase = .connecting("Đang tìm và bắt tay StandardAuth...")
            showToast("Đang kết nối tới \(displayChargerName)...")
            do {
                let uuid = UUID(uuidString: profile.peripheralUUID)
                let transport = CoreBluetoothTransport(
                    peripheralID: uuid,
                    mac: profile.mac.isEmpty ? nil : profile.mac,
                    scanTimeout: 12.0
                )
                let newClient = try CuktechUltraClient(
                    transport: transport,
                    tokenHex: bleTokenHex,
                    requestTimeout: 10.0
                )
                await attachAndConnect(newClient)
            } catch {
                phase = .error(error.localizedDescription)
                showToast("Kết nối thất bại")
            }
        }
    }

    public func disconnect() {
        Task {
            await disconnectInternal()
            phase = .disconnected
            showToast("Đã ngắt kết nối củ sạc")
        }
    }

    private func attachAndConnect(_ newClient: CuktechUltraClient) async {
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
            if let resolvedID = await newClient.resolvedPeripheralID {
                profile.peripheralUUID = resolvedID.uuidString
                ChargerStorage.shared.saveProfile(profile)
            }
            applyIncomingState(initialState)
            phase = .connected
            showToast("Đã kết nối thành công với \(displayChargerName)")
            startBackgroundPolling()
        } catch {
            self.client = nil
            phase = .error(error.localizedDescription)
            showToast("Không thể kết nối: \(error.localizedDescription)")
        }
    }

    private func disconnectInternal() async {
        pollTask?.cancel()
        pollTask = nil
        if let existing = client {
            await existing.disconnect()
        }
        client = nil
        state.connected = false
    }

    private func handleUnexpectedDisconnect() {
        pollTask?.cancel()
        pollTask = nil
        client = nil
        state.connected = false
        phase = .error("Mất kết nối Bluetooth với củ sạc. Nhấn Kết nối lại.")
    }

    private func applyIncomingState(_ updated: ChargerState) {
        self.state = updated
        if updated.connected {
            let sample = PowerSample(
                timestamp: Date(),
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

    /// Adaptive background telemetry poll (keeps USB-C3 & USB-A fresh since AD1204U only auto-pushes C1/C2).
    private func startBackgroundPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard !Task.isCancelled else { break }
                guard let self else { break }
                guard self.autoPollEnabled, self.phase.isConnected, let activeClient = self.client else { continue }
                _ = try? await activeClient.refreshTelemetry()
            }
        }
    }

    // MARK: - Charger Commands

    public func refreshAll() {
        runCommand(successMessage: "Đã đồng bộ dữ liệu mới nhất") { client in
            _ = try await client.refresh()
        }
    }

    public func setSceneMode(_ mode: SceneMode) {
        runCommand(successMessage: "Chế độ: \(mode.title)") { client in
            try await client.setSceneMode(mode)
        }
    }

    public func setPortEnabled(_ port: ChargerPort, enabled: Bool) {
        runCommand(successMessage: "\(port.displayName): \(enabled ? "Đã bật" : "Đã tắt")") { client in
            try await client.setPortEnabled(port, enabled: enabled)
        }
    }

    public func setPortTimer(_ port: ChargerPort, minutes: Int) {
        let msg = minutes == 0
            ? "Đã tắt hẹn giờ \(port.displayName)"
            : "Hẹn tắt \(port.displayName) sau \(CuktechCodec.formatTimerVerbose(minutes))"
        runCommand(successMessage: msg) { client in
            try await client.setPortTimer(port, minutes: minutes)
        }
    }

    public func setUSBAAlwaysOn(_ enabled: Bool) {
        runCommand(successMessage: "Sạc dòng nhỏ Cổng A: \(enabled ? "Bật (4 giờ)" : "Tắt")") { client in
            try await client.setUSBAAlwaysOn(enabled)
        }
    }

    public func setScreenTimeout(_ timeout: ScreenTimeout) {
        runCommand(successMessage: "Thời gian sáng màn hình: \(timeout.title)") { client in
            try await client.setScreenTimeout(timeout)
        }
    }

    public func setScreenLanguage(_ language: ScreenLanguage) {
        runCommand(successMessage: "Ngôn ngữ màn hình: \(language.title)") { client in
            try await client.setScreenLanguage(language)
        }
    }

    public func setScreenOffWhileIdle(_ enabled: Bool) {
        runCommand(successMessage: "Tự tắt màn hình khi không tải: \(enabled ? "Bật" : "Tắt")") { client in
            try await client.setScreenOffWhileIdle(enabled)
        }
    }

    public func setScreenDirectionLock(_ locked: Bool) {
        runCommand(successMessage: "Khóa xoay màn hình: \(locked ? "Bật" : "Tắt")") { client in
            try await client.setScreenDirectionLock(locked)
        }
    }

    public func updateProtocolV1(_ transform: @escaping (inout LegacyProtocolSwitches) -> Void) {
        var next = state.protocolV1
        transform(&next)
        runCommand(successMessage: "Đã cập nhật giao thức sạc (v1)") { client in
            try await client.setProtocolSwitchesV1(next)
        }
    }

    public func updateProtocolV2(_ transform: @escaping (inout ExtendedProtocolSwitches) -> Void) {
        var next = state.protocolV2
        transform(&next)
        runCommand(successMessage: "Đã cập nhật giao thức sạc theo cổng") { client in
            try await client.setProtocolSwitchesV2(next)
        }
    }

    public func resetFactorySettings() {
        runCommand(successMessage: "Đã khôi phục cài đặt gốc củ sạc") { client in
            try await client.resetFactorySettings()
        }
    }

    public func resetSessionEnergy() {
        Task {
            await client?.resetSessionEnergy()
            powerHistory.removeAll()
            showToast("Đã đặt lại bộ đếm Wh & biểu đồ")
        }
    }

    private func runCommand(
        successMessage: String,
        action: @escaping (CuktechUltraClient) async throws -> Void
    ) {
        guard let activeClient = client, phase.isConnected else {
            showToast("Chưa kết nối tới củ sạc")
            return
        }
        isPerformingCommand = true
        Task {
            defer { self.isPerformingCommand = false }
            do {
                try await action(activeClient)
                self.showToast(successMessage)
            } catch {
                self.showToast("Lỗi: \(error.localizedDescription)")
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
