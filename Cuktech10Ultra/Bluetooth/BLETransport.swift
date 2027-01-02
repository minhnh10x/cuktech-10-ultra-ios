import CoreBluetooth
import Foundation

public struct DiscoveredCharger: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let rssi: Int
    public let mac: String?
    public let pdid: UInt16?
    public let isOSConnected: Bool
    public let likelyCuktech10Ultra: Bool

    public init(
        id: UUID,
        name: String,
        rssi: Int,
        mac: String?,
        pdid: UInt16?,
        isOSConnected: Bool = false,
        likelyCuktech10Ultra: Bool
    ) {
        self.id = id
        self.name = name
        self.rssi = rssi
        self.mac = mac
        self.pdid = pdid
        self.isOSConnected = isOSConnected
        self.likelyCuktech10Ultra = likelyCuktech10Ultra
    }
}

public enum BLETransportError: Error, LocalizedError {
    case bluetoothUnavailable(String)
    case deviceNotFound
    case serviceNotFound
    case characteristicNotFound(String)
    case connectionFailed(String)
    case disconnected
    case timeout(String)

    public var errorDescription: String? {
        switch self {
        case .bluetoothUnavailable(let msg):
            return "Bluetooth chưa sẵn sàng: \(msg)"
        case .deviceNotFound:
            return "Không tìm thấy củ sạc Cuktech 10 Ultra. Đảm bảo củ sạc đang cắm điện, ở gần iPhone và không bị app Mi Home giữ kết nối."
        case .serviceNotFound:
            return "Thiết bị này không tương thích với giao thức sạc Cuktech."
        case .characteristicNotFound(let uuid):
            return "Không tìm thấy kênh giao tiếp Bluetooth (\(uuid))."
        case .connectionFailed(let msg):
            return "Kết nối Bluetooth thất bại: \(msg)"
        case .disconnected:
            return "Đã ngắt kết nối Bluetooth với củ sạc."
        case .timeout(let step):
            return "Quá thời gian chờ khi \(step)."
        }
    }
}

/// Async BLE GATT transport abstraction (implemented by CoreBluetoothTransport & MockChargerTransport).
public protocol BLETransport: AnyObject, Sendable {
    var isConnected: Bool { get async }
    var resolvedPeripheralID: UUID? { get async }
    var resolvedMAC: String? { get async }
    func setDisconnectHandler(_ handler: (@Sendable () async -> Void)?) async
    func connect() async throws
    func disconnect() async
    func readCharacteristic(uuid: String) async throws -> Data
    func writeCharacteristic(uuid: String, data: Data, withResponse: Bool) async throws
    func startNotify(uuid: String, handler: @escaping @Sendable (Data) -> Void) async throws
    func stopNotify(uuid: String) async
}

public extension BLETransport {
    var resolvedMAC: String? { get async { nil } }
}

// MARK: - CoreBluetooth Manager & Transport

/// Shared CoreBluetooth scanner for discovering nearby Cuktech 10 Ultra (`0xFE95` / `0x660E`) chargers.
/// Lazily initializes `CBCentralManager` only when scanning begins so cold app launch never triggers Bluetooth TCC prematurely.
public final class CuktechBLEScanner: NSObject, CBCentralManagerDelegate {
    private var centralManager: CBCentralManager?
    private let queue = DispatchQueue(label: "com.cuktech.ble.scanner")
    private var discoveredMap: [UUID: DiscoveredCharger] = [:]
    private var onUpdate: (([DiscoveredCharger]) -> Void)?
    private var stateWaiters: [CheckedContinuation<Void, Error>] = []
    private var isScanning = false

    private static let fe95UUID = CBUUID(string: "FE95")

    public override init() {
        super.init()
    }

    /// Must be called on `queue`.
    private func getOrCreateCentralManager() -> CBCentralManager {
        if let existing = centralManager {
            return existing
        }
        let manager = CBCentralManager(
            delegate: self,
            queue: queue,
            options: [CBCentralManagerOptionShowPowerAlertKey: true]
        )
        centralManager = manager
        return manager
    }

    public func ensurePoweredOn(timeout: TimeInterval = 5.0) async throws {
        let currentState = queue.sync { getOrCreateCentralManager().state }
        if currentState == .poweredOn { return }
        if currentState == .unauthorized {
            throw BLETransportError.bluetoothUnavailable("Ứng dụng chưa được cấp quyền Bluetooth trong Cài đặt iOS")
        }
        if currentState == .unsupported {
            throw BLETransportError.bluetoothUnavailable("Thiết bị không hỗ trợ Bluetooth LE")
        }
        if currentState == .poweredOff {
            throw BLETransportError.bluetoothUnavailable("Hãy bật Bluetooth trên iPhone")
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                let manager = self.getOrCreateCentralManager()
                if manager.state == .poweredOn {
                    continuation.resume()
                    return
                }
                self.stateWaiters.append(continuation)
                self.queue.asyncAfter(deadline: .now() + timeout) {
                    if !self.stateWaiters.isEmpty {
                        let waiters = self.stateWaiters
                        self.stateWaiters.removeAll()
                        let state = self.centralManager?.state ?? .unknown
                        let err = BLETransportError.bluetoothUnavailable(self.describeState(state))
                        waiters.forEach { $0.resume(throwing: err) }
                    }
                }
            }
        }
    }

    public func startScanning(onUpdate: @escaping ([DiscoveredCharger]) -> Void) async throws {
        try await ensurePoweredOn()
        queue.async {
            let manager = self.getOrCreateCentralManager()
            self.discoveredMap.removeAll()
            self.onUpdate = onUpdate
            self.isScanning = true

            // Step 0: Include any 0xFE95 peripherals already connected at iOS system level
            let osConnected = manager.retrieveConnectedPeripherals(withServices: [Self.fe95UUID])
            for peripheral in osConnected {
                let rawName = peripheral.name ?? "Thiết bị Cuktech"
                let lower = rawName.lowercased()
                let likely = lower.contains("cuktech") || lower.contains("ad1204") || lower.contains("njcuk") || lower.contains("10 ultra")
                let item = DiscoveredCharger(
                    id: peripheral.identifier,
                    name: rawName,
                    rssi: 0,
                    mac: nil,
                    pdid: nil,
                    isOSConnected: true,
                    likelyCuktech10Ultra: likely
                )
                self.discoveredMap[peripheral.identifier] = item
            }
            self.emitSorted()

            manager.scanForPeripherals(
                withServices: nil,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
            )
        }
    }

    public func stopScanning() {
        queue.async {
            if self.isScanning {
                self.centralManager?.stopScan()
                self.isScanning = false
            }
            self.onUpdate = nil
        }
    }

    private func emitSorted() {
        let sorted = discoveredMap.values.sorted { lhs, rhs in
            if lhs.likelyCuktech10Ultra != rhs.likelyCuktech10Ultra {
                return lhs.likelyCuktech10Ultra
            }
            if lhs.isOSConnected != rhs.isOSConnected {
                return lhs.isOSConnected
            }
            return lhs.rssi > rhs.rssi
        }
        onUpdate?(sorted)
    }

    private func describeState(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: return "Đã bật"
        case .poweredOff: return "Bluetooth đang tắt"
        case .unauthorized: return "Chưa cấp quyền Bluetooth"
        case .unsupported: return "Không hỗ trợ Bluetooth LE"
        case .resetting: return "Đang khởi động lại Bluetooth"
        case .unknown: return "Đang khởi tạo Bluetooth..."
        @unknown default: return "Trạng thái không xác định"
        }
    }

    // MARK: - CBCentralManagerDelegate

    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard !stateWaiters.isEmpty else { return }
        switch central.state {
        case .poweredOn:
            let waiters = stateWaiters
            stateWaiters.removeAll()
            waiters.forEach { $0.resume() }
        case .poweredOff, .unauthorized, .unsupported:
            let waiters = stateWaiters
            stateWaiters.removeAll()
            let err = BLETransportError.bluetoothUnavailable(describeState(central.state))
            waiters.forEach { $0.resume(throwing: err) }
        default:
            break
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let serviceData = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]
        let fe95Data = serviceData?[Self.fe95UUID]
        let beacon = fe95Data.flatMap { CuktechCodec.parseMiBeaconFE95($0) }

        let serviceUUIDs = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let hasFE95 = beacon != nil || serviceUUIDs.contains(Self.fe95UUID)

        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = peripheral.name ?? advName ?? ""
        let lower = name.lowercased()
        let nameMatch = lower.contains("cuktech") || lower.contains("ad1204") || lower.contains("njcuk") || lower.contains("10 ultra")

        guard hasFE95 || nameMatch else { return }

        let likely = (beacon?.pdid == CuktechConstants.targetPDID) || nameMatch
        let existing = discoveredMap[peripheral.identifier]
        let mergedMAC = beacon?.mac ?? existing?.mac
        let mergedPDID = beacon?.pdid ?? existing?.pdid
        let displayName = name.isEmpty ? (existing?.name ?? "CUKTECH 10 Ultra") : name

        discoveredMap[peripheral.identifier] = DiscoveredCharger(
            id: peripheral.identifier,
            name: displayName,
            rssi: RSSI.intValue,
            mac: mergedMAC,
            pdid: mergedPDID,
            isOSConnected: false,
            likelyCuktech10Ultra: likely || (existing?.likelyCuktech10Ultra ?? false)
        )
        emitSorted()
    }
}

/// Real CoreBluetooth GATT transport for Cuktech 10 Ultra (`0xFE95`).
public final class CoreBluetoothTransport: NSObject, BLETransport, @unchecked Sendable {
    private let targetPeripheralID: UUID?
    private let targetMAC: String?
    private let scanTimeout: TimeInterval

    private let queue = DispatchQueue(label: "com.cuktech.ble.transport")
    private var centralManager: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var characteristics: [CBUUID: CBCharacteristic] = [:]
    private var notifyHandlers: [CBUUID: @Sendable (Data) -> Void] = [:]
    private var disconnectHandler: (@Sendable () async -> Void)?

    private var _resolvedID: UUID?
    private var _resolvedMAC: String?
    private var _connected = false

    // One-shot continuations guarded on `queue`
    private var powerOnContinuation: CheckedContinuation<Void, Error>?
    private var scanContinuation: CheckedContinuation<CBPeripheral, Error>?
    private var fallbackCandidate: CBPeripheral?
    private var fallbackMAC: String?
    private var connectContinuation: CheckedContinuation<Void, Error>?
    private var discoverServicesContinuation: CheckedContinuation<CBService, Error>?
    private var discoverCharsContinuation: CheckedContinuation<Void, Error>?
    private var readContinuations: [CBUUID: CheckedContinuation<Data, Error>] = [:]
    private var writeContinuations: [CBUUID: CheckedContinuation<Void, Error>] = [:]
    private var notifyStateContinuations: [CBUUID: CheckedContinuation<Void, Error>] = [:]

    private static let fe95UUID = CBUUID(string: "FE95")

    public init(peripheralID: UUID? = nil, mac: String? = nil, scanTimeout: TimeInterval = 12.0) {
        self.targetPeripheralID = peripheralID
        self.targetMAC = mac.flatMap { $0.isEmpty ? nil : CuktechCodec.normalizeMAC($0) }
        self.scanTimeout = scanTimeout
        self._resolvedID = peripheralID
        self._resolvedMAC = self.targetMAC
        super.init()
        self.centralManager = CBCentralManager(delegate: self, queue: queue)
    }

    public var isConnected: Bool {
        get async {
            queue.sync { _connected && peripheral?.state == .connected }
        }
    }

    public var resolvedPeripheralID: UUID? {
        get async {
            queue.sync { _resolvedID }
        }
    }

    public var resolvedMAC: String? {
        get async {
            queue.sync { _resolvedMAC }
        }
    }

    public func setDisconnectHandler(_ handler: (@Sendable () async -> Void)?) async {
        queue.sync { disconnectHandler = handler }
    }

    public func connect() async throws {
        try await waitForPowerOn()
        let foundPeripheral = try await resolvePeripheral()
        try await connectToPeripheral(foundPeripheral)
        let fe95Service = try await discoverFE95Service(on: foundPeripheral)
        try await discoverCharacteristics(for: fe95Service, on: foundPeripheral)
    }

    public func disconnect() async {
        queue.sync {
            _connected = false
            centralManager.stopScan()
            if let p = peripheral {
                centralManager.cancelPeripheralConnection(p)
            }
            peripheral = nil
            characteristics.removeAll()
            notifyHandlers.removeAll()
            failPendingContinuations(with: BLETransportError.disconnected)
        }
    }

    public func readCharacteristic(uuid: String) async throws -> Data {
        let cbUUID = CBUUID(string: uuid)
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard let p = self.peripheral, p.state == .connected else {
                    continuation.resume(throwing: BLETransportError.disconnected)
                    return
                }
                guard let char = self.characteristics[cbUUID] else {
                    continuation.resume(throwing: BLETransportError.characteristicNotFound(uuid))
                    return
                }
                self.readContinuations[cbUUID] = continuation
                p.readValue(for: char)
                self.queue.asyncAfter(deadline: .now() + 8.0) {
                    if let pending = self.readContinuations.removeValue(forKey: cbUUID) {
                        pending.resume(throwing: BLETransportError.timeout("đọc GATT \(uuid)"))
                    }
                }
            }
        }
    }

    public func writeCharacteristic(uuid: String, data: Data, withResponse: Bool) async throws {
        let cbUUID = CBUUID(string: uuid)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                guard let p = self.peripheral, p.state == .connected else {
                    continuation.resume(throwing: BLETransportError.disconnected)
                    return
                }
                guard let char = self.characteristics[cbUUID] else {
                    continuation.resume(throwing: BLETransportError.characteristicNotFound(uuid))
                    return
                }
                // Adaptive write mode matching actual GATT properties on CoreBluetooth
                let effectiveType: CBCharacteristicWriteType
                if withResponse {
                    effectiveType = char.properties.contains(.write) ? .withResponse : .withoutResponse
                } else {
                    effectiveType = char.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
                }

                if effectiveType == .withResponse {
                    self.writeContinuations[cbUUID] = continuation
                    p.writeValue(data, for: char, type: .withResponse)
                    self.queue.asyncAfter(deadline: .now() + 8.0) {
                        if let pending = self.writeContinuations.removeValue(forKey: cbUUID) {
                            pending.resume(throwing: BLETransportError.timeout("ghi GATT \(uuid)"))
                        }
                    }
                } else {
                    p.writeValue(data, for: char, type: .withoutResponse)
                    continuation.resume()
                }
            }
        }
    }

    public func startNotify(uuid: String, handler: @escaping @Sendable (Data) -> Void) async throws {
        let cbUUID = CBUUID(string: uuid)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                guard let p = self.peripheral, p.state == .connected else {
                    continuation.resume(throwing: BLETransportError.disconnected)
                    return
                }
                guard let char = self.characteristics[cbUUID] else {
                    continuation.resume(throwing: BLETransportError.characteristicNotFound(uuid))
                    return
                }
                self.notifyHandlers[cbUUID] = handler
                if char.isNotifying {
                    continuation.resume()
                    return
                }
                self.notifyStateContinuations[cbUUID] = continuation
                p.setNotifyValue(true, for: char)
                self.queue.asyncAfter(deadline: .now() + 8.0) {
                    if let pending = self.notifyStateContinuations.removeValue(forKey: cbUUID) {
                        pending.resume(throwing: BLETransportError.timeout("bật notify \(uuid)"))
                    }
                }
            }
        }
    }

    public func stopNotify(uuid: String) async {
        let cbUUID = CBUUID(string: uuid)
        queue.async {
            self.notifyHandlers.removeValue(forKey: cbUUID)
            if let p = self.peripheral, p.state == .connected, let char = self.characteristics[cbUUID], char.isNotifying {
                p.setNotifyValue(false, for: char)
            }
        }
    }

    // MARK: - Connection Steps

    private func waitForPowerOn() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                switch self.centralManager.state {
                case .poweredOn:
                    continuation.resume()
                case .poweredOff:
                    continuation.resume(throwing: BLETransportError.bluetoothUnavailable("Bluetooth đang tắt"))
                case .unauthorized:
                    continuation.resume(throwing: BLETransportError.bluetoothUnavailable("Chưa cấp quyền Bluetooth"))
                case .unsupported:
                    continuation.resume(throwing: BLETransportError.bluetoothUnavailable("Không hỗ trợ BLE"))
                default:
                    self.powerOnContinuation = continuation
                    self.queue.asyncAfter(deadline: .now() + 6.0) {
                        if let pending = self.powerOnContinuation {
                            self.powerOnContinuation = nil
                            pending.resume(throwing: BLETransportError.timeout("khởi tạo Bluetooth"))
                        }
                    }
                }
            }
        }
    }

    private func resolvePeripheral() async throws -> CBPeripheral {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CBPeripheral, Error>) in
            queue.async {
                // Step 0: Check OS-connected 0xFE95 peripherals first (works even when charger stops advertising)
                let osConnected = self.centralManager.retrieveConnectedPeripherals(withServices: [Self.fe95UUID])
                if let targetID = self.targetPeripheralID,
                   let match = osConnected.first(where: { $0.identifier == targetID }) {
                    self._resolvedID = match.identifier
                    continuation.resume(returning: match)
                    return
                }
                if self.targetPeripheralID == nil, self.targetMAC == nil,
                   let match = osConnected.first(where: {
                       let n = ($0.name ?? "").lowercased()
                       return n.contains("ad1204") || n.contains("cuktech") || n.contains("njcuk")
                   }) {
                    self._resolvedID = match.identifier
                    continuation.resume(returning: match)
                    return
                }

                // Step 1: Try CoreBluetooth cached peripheral by UUID directly
                if let targetID = self.targetPeripheralID,
                   let cached = self.centralManager.retrievePeripherals(withIdentifiers: [targetID]).first {
                    self._resolvedID = cached.identifier
                    continuation.resume(returning: cached)
                    return
                }

                // Step 2: Active BLE scan matching UUID, MiBeacon MAC, or PDID 0x660E
                self.fallbackCandidate = nil
                self.fallbackMAC = nil
                self.scanContinuation = continuation
                self.centralManager.scanForPeripherals(
                    withServices: nil,
                    options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
                )

                self.queue.asyncAfter(deadline: .now() + self.scanTimeout) {
                    guard let pending = self.scanContinuation else { return }
                    self.scanContinuation = nil
                    self.centralManager.stopScan()
                    if let fallback = self.fallbackCandidate {
                        self._resolvedID = fallback.identifier
                        if let mac = self.fallbackMAC { self._resolvedMAC = mac }
                        pending.resume(returning: fallback)
                    } else {
                        pending.resume(throwing: BLETransportError.deviceNotFound)
                    }
                }
            }
        }
    }

    private func connectToPeripheral(_ target: CBPeripheral) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                self.peripheral = target
                target.delegate = self
                if target.state == .connected {
                    self._connected = true
                    continuation.resume()
                    return
                }
                self.connectContinuation = continuation
                self.centralManager.connect(target, options: nil)
                self.queue.asyncAfter(deadline: .now() + 15.0) {
                    if let pending = self.connectContinuation {
                        self.connectContinuation = nil
                        self.centralManager.cancelPeripheralConnection(target)
                        pending.resume(throwing: BLETransportError.timeout("kết nối GATT"))
                    }
                }
            }
        }
    }

    private func discoverFE95Service(on target: CBPeripheral) async throws -> CBService {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                if let existing = target.services?.first(where: { $0.uuid == Self.fe95UUID }) {
                    continuation.resume(returning: existing)
                    return
                }
                self.discoverServicesContinuation = continuation
                target.discoverServices([Self.fe95UUID])
                self.queue.asyncAfter(deadline: .now() + 10.0) {
                    if let pending = self.discoverServicesContinuation {
                        self.discoverServicesContinuation = nil
                        pending.resume(throwing: BLETransportError.timeout("tìm dịch vụ 0xFE95"))
                    }
                }
            }
        }
    }

    private func discoverCharacteristics(for service: CBService, on target: CBPeripheral) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                self.discoverCharsContinuation = continuation
                target.discoverCharacteristics(nil, for: service)
                self.queue.asyncAfter(deadline: .now() + 10.0) {
                    if let pending = self.discoverCharsContinuation {
                        self.discoverCharsContinuation = nil
                        pending.resume(throwing: BLETransportError.timeout("tìm GATT characteristics"))
                    }
                }
            }
        }
    }

    private func failPendingContinuations(with error: Error) {
        if let c = powerOnContinuation { powerOnContinuation = nil; c.resume(throwing: error) }
        if let c = scanContinuation { scanContinuation = nil; c.resume(throwing: error) }
        if let c = connectContinuation { connectContinuation = nil; c.resume(throwing: error) }
        if let c = discoverServicesContinuation { discoverServicesContinuation = nil; c.resume(throwing: error) }
        if let c = discoverCharsContinuation { discoverCharsContinuation = nil; c.resume(throwing: error) }
        for (_, c) in readContinuations { c.resume(throwing: error) }
        readContinuations.removeAll()
        for (_, c) in writeContinuations { c.resume(throwing: error) }
        writeContinuations.removeAll()
        for (_, c) in notifyStateContinuations { c.resume(throwing: error) }
        notifyStateContinuations.removeAll()
    }
}

// MARK: - CBCentralManagerDelegate & CBPeripheralDelegate

extension CoreBluetoothTransport: CBCentralManagerDelegate, CBPeripheralDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard let pending = powerOnContinuation else { return }
        switch central.state {
        case .poweredOn:
            powerOnContinuation = nil
            pending.resume()
        case .poweredOff:
            powerOnContinuation = nil
            pending.resume(throwing: BLETransportError.bluetoothUnavailable("Bluetooth đang tắt"))
        case .unauthorized:
            powerOnContinuation = nil
            pending.resume(throwing: BLETransportError.bluetoothUnavailable("Chưa cấp quyền Bluetooth"))
        case .unsupported:
            powerOnContinuation = nil
            pending.resume(throwing: BLETransportError.bluetoothUnavailable("Không hỗ trợ BLE"))
        default:
            break
        }
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard let pending = scanContinuation else { return }

        let serviceData = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]
        let fe95Data = serviceData?[Self.fe95UUID]
        let beacon = fe95Data.flatMap { CuktechCodec.parseMiBeaconFE95($0) }

        if let targetID = targetPeripheralID, peripheral.identifier == targetID {
            scanContinuation = nil
            central.stopScan()
            _resolvedID = peripheral.identifier
            if let foundMAC = beacon?.mac {
                _resolvedMAC = CuktechCodec.normalizeMAC(foundMAC)
            }
            pending.resume(returning: peripheral)
            return
        }

        if let expectedMAC = targetMAC, let foundMAC = beacon?.mac,
           CuktechCodec.normalizeMAC(foundMAC) == expectedMAC {
            scanContinuation = nil
            central.stopScan()
            _resolvedID = peripheral.identifier
            _resolvedMAC = expectedMAC
            pending.resume(returning: peripheral)
            return
        }

        let advName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? "").lowercased()
        let devName = (peripheral.name ?? "").lowercased()
        let isCuktech = (beacon?.pdid == CuktechConstants.targetPDID)
            || devName.contains("ad1204")
            || devName.contains("cuktech")
            || advName.contains("ad1204")
            || advName.contains("cuktech")

        if isCuktech {
            let normalizedMAC = beacon?.mac.map { CuktechCodec.normalizeMAC($0) }
            if targetPeripheralID == nil && targetMAC == nil {
                scanContinuation = nil
                central.stopScan()
                _resolvedID = peripheral.identifier
                if let normalizedMAC { _resolvedMAC = normalizedMAC }
                pending.resume(returning: peripheral)
            } else {
                fallbackCandidate = peripheral
                if let normalizedMAC { fallbackMAC = normalizedMAC }
            }
        }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        _connected = true
        if let pending = connectContinuation {
            connectContinuation = nil
            pending.resume()
        }
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        _connected = false
        if let pending = connectContinuation {
            connectContinuation = nil
            pending.resume(throwing: BLETransportError.connectionFailed(error?.localizedDescription ?? "Unknown error"))
        }
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let wasConnected = _connected
        _connected = false
        failPendingContinuations(with: BLETransportError.disconnected)
        if wasConnected, let handler = disconnectHandler {
            Task { await handler() }
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let pending = discoverServicesContinuation else { return }
        discoverServicesContinuation = nil
        if let error {
            pending.resume(throwing: error)
            return
        }
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.fe95UUID }) else {
            pending.resume(throwing: BLETransportError.serviceNotFound)
            return
        }
        pending.resume(returning: service)
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let pending = discoverCharsContinuation else { return }
        discoverCharsContinuation = nil
        if let error {
            pending.resume(throwing: error)
            return
        }
        characteristics.removeAll()
        for char in service.characteristics ?? [] {
            characteristics[char.uuid] = char
        }
        pending.resume()
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let pending = readContinuations.removeValue(forKey: characteristic.uuid) {
            if let error {
                pending.resume(throwing: error)
            } else {
                pending.resume(returning: characteristic.value ?? Data())
            }
            return
        }
        guard error == nil, let data = characteristic.value else { return }
        if let handler = notifyHandlers[characteristic.uuid] {
            handler(data)
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let pending = writeContinuations.removeValue(forKey: characteristic.uuid) {
            if let error {
                pending.resume(throwing: error)
            } else {
                pending.resume()
            }
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let pending = notifyStateContinuations.removeValue(forKey: characteristic.uuid) {
            if let error {
                pending.resume(throwing: error)
            } else {
                pending.resume()
            }
        }
    }
}
