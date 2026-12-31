import Foundation

public enum CuktechClientError: Error, LocalizedError {
    case notConnected
    case authRejected(String)
    case requestTimeout(UInt16)
    case invalidParameter(String)

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Chưa kết nối tới củ sạc Cuktech 10 Ultra."
        case .authRejected(let hex):
            return "Củ sạc từ chối đăng nhập StandardAuth (mã \(hex)). Kiểm tra lại 12-byte BLE Token."
        case .requestTimeout(let tid):
            return "Quá thời gian chờ phản hồi lệnh MIoT Spec (tid=\(tid))."
        case .invalidParameter(let msg):
            return msg
        }
    }
}

/// High-level standalone offline BLE client for CUKTECH 10 GaN Charger Ultra (`njcuk.fitting.ad1204`).
public actor CuktechUltraClient {
    private let transport: any BLETransport
    private let token: Data
    private let requestTimeout: TimeInterval

    public private(set) var state = ChargerState()
    private var cipher: MscCipher?
    private var specVersion: UInt8 = 2
    private var nextTID: UInt16 = 1

    private var authCtrlQueue = AsyncWaitQueue<Data>()
    private var authChannel: ParcelChannel?
    private var specCmdChannel: ParcelChannel?
    private var specNotifyChannel: ParcelChannel?

    private var pendingRequests: [UInt16: CheckedContinuation<SpecFrame, Error>] = [:]
    private let specMutex = AsyncMutex()
    private var onStateUpdate: (@Sendable (ChargerState) async -> Void)?
    private var onDisconnect: (@Sendable () async -> Void)?
    private var lastEnergyTimestamp: Date?

    public init(
        transport: any BLETransport,
        tokenHex: String,
        requestTimeout: TimeInterval = 10.0
    ) throws {
        self.transport = transport
        self.token = try StandardAuthCrypto.parseTokenHex(tokenHex)
        self.requestTimeout = requestTimeout
    }

    public func setHandlers(
        onStateUpdate: (@Sendable (ChargerState) async -> Void)?,
        onDisconnect: (@Sendable () async -> Void)?
    ) {
        self.onStateUpdate = onStateUpdate
        self.onDisconnect = onDisconnect
    }

    public var isConnected: Bool {
        get async {
            let tConnected = await transport.isConnected
            return tConnected && cipher != nil
        }
    }

    public var resolvedPeripheralID: UUID? {
        get async { await transport.resolvedPeripheralID }
    }

    /// Connect over BLE, run MiBLE Standard Auth handshake, exchange Spec version, and fetch full state.
    public func connect(fetchInitialState: Bool = true) async throws -> ChargerState {
        await transport.setDisconnectHandler { [weak self] in
            await self?.handleUnexpectedDisconnect()
        }

        try await transport.connect()
        do {
            authCtrlQueue = AsyncWaitQueue<Data>()
            let transportRef = transport

            let authCh = ParcelChannel(name: "0019", ackTimeout: requestTimeout) { data in
                try await transportRef.writeCharacteristic(uuid: CuktechConstants.charAuthData, data: data, withResponse: false)
            }
            let specCmdCh = ParcelChannel(
                name: "001A",
                ackTimeout: requestTimeout,
                writeHandler: { data in
                    try await transportRef.writeCharacteristic(uuid: CuktechConstants.charSpecCmd, data: data, withResponse: false)
                },
                onParcel: { [weak self] parcel in
                    await self?.handleSpecParcel(parcel)
                }
            )
            let specNotifyCh = ParcelChannel(
                name: "001B",
                ackTimeout: requestTimeout,
                writeHandler: { data in
                    try await transportRef.writeCharacteristic(uuid: CuktechConstants.charSpecNotify, data: data, withResponse: false)
                },
                onParcel: { [weak self] parcel in
                    await self?.handleSpecParcel(parcel)
                }
            )

            self.authChannel = authCh
            self.specCmdChannel = specCmdCh
            self.specNotifyChannel = specNotifyCh

            // Step 1: Subscribe 0019 and 0010 notifications
            try await transport.startNotify(uuid: CuktechConstants.charAuthData) { raw in
                Task { await authCh.handleNotification(raw) }
            }
            let ctrlQueue = authCtrlQueue
            try await transport.startNotify(uuid: CuktechConstants.charAuthCtrl) { raw in
                Task { await ctrlQueue.enqueue(raw) }
            }

            // Step 2: Optional firmware read on 0004
            if let fwRaw = try? await transport.readCharacteristic(uuid: CuktechConstants.charFirmware) {
                let fwStr = String(decoding: fwRaw, as: UTF8.self)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\0 \r\n"))
                if !fwStr.isEmpty {
                    state.firmwareRevision = fwStr
                    state.specV2Supported = CuktechCodec.supportsSpecV2(fwStr)
                }
            }

            // Step 3: MiBLE Standard Auth handshake (HKDF-SHA256 + HMAC-SHA256 + AES-128-CCM)
            try await performStandardAuthLogin()

            // Step 4: Subscribe 001A (Spec cmd/rsp) and 001B (unsolicited push)
            try await transport.startNotify(uuid: CuktechConstants.charSpecCmd) { raw in
                Task { await specCmdCh.handleNotification(raw) }
            }
            try await transport.startNotify(uuid: CuktechConstants.charSpecNotify) { raw in
                Task { await specNotifyCh.handleNotification(raw) }
            }

            // Step 5: MIoT-BLE Spec protocol_exchange (0xF0)
            await exchangeProtocolVersion()

            state.connected = true
            lastEnergyTimestamp = Date()

            // Step 6: Trigger live telemetry push (enter = 2) and sync full charger state
            if fetchInitialState {
                _ = try? await sendEnterApp()
                _ = try await refresh()
            }

            await emitState()
            return state
        } catch {
            await disconnect()
            throw error
        }
    }

    public func disconnect() async {
        await transport.setDisconnectHandler(nil)
        state.connected = false
        cipher = nil
        lastEnergyTimestamp = nil

        let pending = pendingRequests
        pendingRequests.removeAll()
        for (_, cont) in pending {
            cont.resume(throwing: BLETransportError.disconnected)
        }
        await authChannel?.cancelAll()
        await specCmdChannel?.cancelAll()
        await specNotifyChannel?.cancelAll()
        await authCtrlQueue.cancelAll(with: BLETransportError.disconnected)

        for uuid in [
            CuktechConstants.charSpecNotify,
            CuktechConstants.charSpecCmd,
            CuktechConstants.charAuthCtrl,
            CuktechConstants.charAuthData,
        ] {
            await transport.stopNotify(uuid: uuid)
        }
        await transport.disconnect()
        await emitState()
    }

    private func handleUnexpectedDisconnect() async {
        state.connected = false
        cipher = nil
        let pending = pendingRequests
        pendingRequests.removeAll()
        for (_, cont) in pending {
            cont.resume(throwing: BLETransportError.disconnected)
        }
        await emitState()
        await onDisconnect?()
    }

    // MARK: - Layer 2: Standard Auth Handshake

    private func performStandardAuthLogin() async throws {
        guard let authChannel else { throw CuktechClientError.notConnected }

        // 1. Write 24 00 00 00 to 0010
        try await transport.writeCharacteristic(
            uuid: CuktechConstants.charAuthCtrl,
            data: CuktechConstants.authCmdLoginStart,
            withResponse: false
        )

        // 2. Send 16-byte app_rand over 0019 (data_type = 0x0B)
        let appRand = try StandardAuthCrypto.generateAppRand()
        try await authChannel.send(dataType: CuktechConstants.parcelTypeAppRand, payload: appRand)

        // 3. Receive dev_rand (0x0D) and dev_confirm (0x0C) in any order
        var devRand: Data?
        var devConfirm: Data?
        while devRand == nil || devConfirm == nil {
            let parcel = try await authChannel.receive(timeout: requestTimeout)
            if parcel.dataType == CuktechConstants.parcelTypeDevRand {
                devRand = parcel.payload
            } else if parcel.dataType == CuktechConstants.parcelTypeDevConfirm {
                devConfirm = parcel.payload
            }
        }
        guard let dRand = devRand, let dConfirm = devConfirm else {
            throw MiBLECryptoError.confirmationMismatch
        }

        // 4. Derive 64-byte session keys & verify dev_confirm
        let keys = try StandardAuthCrypto.deriveSessionKeys(token: token, appRand: appRand, devRand: dRand)
        guard StandardAuthCrypto.verifyDevConfirm(devKey: keys.devKey, devRand: dRand, appRand: appRand, devConfirm: dConfirm) else {
            throw MiBLECryptoError.confirmationMismatch
        }

        // 5. Send 32-byte app_confirm over 0019 (data_type = 0x0A)
        let appConfirm = StandardAuthCrypto.computeAppConfirm(appKey: keys.appKey, appRand: appRand, devRand: dRand)
        try await authChannel.send(dataType: CuktechConstants.parcelTypeAppConfirm, payload: appConfirm)

        // 6. Wait for login status notification on 0010 (21 00 00 00 = OK, 23 ... = fail)
        let result = try await authCtrlQueue.dequeue(timeout: requestTimeout) {
            MiBLEParcelError.receiveTimeout("0010")
        }
        guard let first = result.first, first == CuktechConstants.authRspLoginOKPrefix else {
            throw CuktechClientError.authRejected(result.hexString)
        }

        self.cipher = try MscCipher(keys: keys, initialAppCounter: 0)
    }

    // MARK: - Layer 3: MIoT-BLE Spec v2 Dispatch

    private func allocTID() -> UInt16 {
        let tid = nextTID
        nextTID = (nextTID == 0xFFFE) ? 1 : (nextTID + 1)
        return tid
    }

    private func handleSpecParcel(_ parcel: ReceivedParcel) async {
        guard let cipher else { return }
        guard let plaintext = try? cipher.decryptFromDevice(parcel.payload) else { return }
        guard let frame = try? MIoTSpecCodec.decodeFrame(plaintext) else { return }

        if frame.opcode == .propertiesChanged {
            integrateSessionEnergy()
            for prop in frame.properties {
                state.applyProperty(prop)
            }
            await emitState()
            return
        }

        if frame.opcode == .eventOccurred {
            return
        }

        if let cont = pendingRequests.removeValue(forKey: frame.tid) {
            cont.resume(returning: frame)
        } else if frame.opcode == .protocolExchange, let firstKey = pendingRequests.keys.first,
                  let cont = pendingRequests.removeValue(forKey: firstKey) {
            cont.resume(returning: frame)
        }
    }

    private func sendSpecRequest(_ frameBytes: Data, tid: UInt16) async throws -> SpecFrame {
        await specMutex.lock()
        do {
            let result = try await sendSpecRequestUnlocked(frameBytes, tid: tid)
            await specMutex.unlock()
            return result
        } catch {
            await specMutex.unlock()
            throw error
        }
    }

    private func sendSpecRequestUnlocked(_ frameBytes: Data, tid: UInt16) async throws -> SpecFrame {
        guard let cipher, let specCmdChannel else {
            throw CuktechClientError.notConnected
        }
        let encrypted = try cipher.encryptToDevice(frameBytes)
        let timeout = requestTimeout

        return try await withCheckedThrowingContinuation { continuation in
            pendingRequests[tid] = continuation
            Task { [weak self] in
                do {
                    try await specCmdChannel.send(dataType: CuktechConstants.parcelTypeSpec, payload: encrypted)
                } catch {
                    await self?.failRequest(tid: tid, error: error)
                }
            }
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                await self?.failRequest(tid: tid, error: CuktechClientError.requestTimeout(tid))
            }
        }
    }

    private func failRequest(tid: UInt16, error: Error) {
        if let cont = pendingRequests.removeValue(forKey: tid) {
            cont.resume(throwing: error)
        }
    }

    private func exchangeProtocolVersion() async {
        let tid = allocTID()
        guard let req = try? MIoTSpecCodec.encodeProtocolExchange(tid: tid, version: 2) else { return }
        if let rsp = try? await sendSpecRequest(req, tid: tid), rsp.version >= 2 {
            specVersion = rsp.version
        } else {
            specVersion = 2
        }
    }

    // MARK: - Low-level MIoT Spec Operations

    @discardableResult
    public func getProperties(_ reqs: [PropertyReadReq]) async throws -> [PropertyValue] {
        var all: [PropertyValue] = []
        let batchSize = 6
        var idx = 0
        while idx < reqs.count {
            let chunk = Array(reqs[idx..<min(idx + batchSize, reqs.count)])
            let tid = allocTID()
            let frame = try MIoTSpecCodec.encodeGetProperties(tid: tid, properties: chunk, version: specVersion)
            let rsp = try await sendSpecRequest(frame, tid: tid)
            integrateSessionEnergy()
            for prop in rsp.properties {
                state.applyProperty(prop)
                all.append(prop)
            }
            idx += batchSize
        }
        await emitState()
        return all
    }

    @discardableResult
    public func setProperties(_ reqs: [PropertyWriteReq]) async throws -> [PropertyValue] {
        let tid = allocTID()
        let frame = try MIoTSpecCodec.encodeSetProperties(tid: tid, properties: reqs, version: specVersion)
        let rsp = try await sendSpecRequest(frame, tid: tid)
        let okSet = Set(rsp.properties.filter { $0.code == 0 }.map { "\($0.siid).\($0.piid)" })
        for req in reqs where okSet.contains("\(req.siid).\(req.piid)") {
            state.applyProperty(PropertyValue(siid: req.siid, piid: req.piid, code: 0, value: req.value))
        }
        await emitState()
        return rsp.properties
    }

    @discardableResult
    public func doAction(siid: UInt8, aiid: UInt8, args: [ActionArg] = []) async throws -> SpecFrame {
        let tid = allocTID()
        let frame = try MIoTSpecCodec.encodeAction(tid: tid, siid: siid, aiid: aiid, args: args, version: specVersion)
        return try await sendSpecRequest(frame, tid: tid)
    }

    // MARK: - High-level Cuktech 10 Ultra Controls

    @discardableResult
    public func sendEnterApp() async throws -> [PropertyValue] {
        try await setProperties([CuktechCodec.enterAppWrite()])
    }

    @discardableResult
    public func refresh() async throws -> ChargerState {
        _ = try await getProperties(CuktechCodec.deviceInfoReads())
        _ = try await getProperties(CuktechCodec.telemetryReads())
        _ = try await getProperties(CuktechCodec.timerReads())
        _ = try await getProperties(CuktechCodec.settingsReads(includeV2: state.specV2Supported))
        return state
    }

    @discardableResult
    public func refreshTelemetry() async throws -> ChargerState {
        _ = try await getProperties(CuktechCodec.telemetryReads())
        return state
    }

    @discardableResult
    public func refreshTimers() async throws -> ChargerState {
        _ = try await getProperties(CuktechCodec.timerReads())
        return state
    }

    public func setSceneMode(_ mode: SceneMode) async throws {
        _ = try await setProperties([
            PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidSceneMode, value: .uint8(mode.rawValue))
        ])
    }

    public func setPortEnabled(_ port: ChargerPort, enabled: Bool) async throws {
        let mask = CuktechCodec.encodePortMask(
            c1: port == .c1 ? enabled : (state.ports[.c1]?.enabled ?? true),
            c2: port == .c2 ? enabled : (state.ports[.c2]?.enabled ?? true),
            c3: port == .c3 ? enabled : (state.ports[.c3]?.enabled ?? true),
            a: port == .a ? enabled : (state.ports[.a]?.enabled ?? true)
        )
        _ = try await setProperties([
            PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidPortCtrl, value: .uint8(mask))
        ])
    }

    public func setPortTimer(_ port: ChargerPort, minutes: Int) async throws {
        guard (0...1440).contains(minutes) else {
            throw CuktechClientError.invalidParameter("Thời gian hẹn giờ phải từ 0 đến 1440 phút.")
        }
        let enable = minutes > 0
        let delayMask = CuktechCodec.encodePortMask(
            c1: port == .c1 ? enable : (state.ports[.c1]?.delayEnabled ?? false),
            c2: port == .c2 ? enable : (state.ports[.c2]?.delayEnabled ?? false),
            c3: port == .c3 ? enable : (state.ports[.c3]?.delayEnabled ?? false),
            a: port == .a ? enable : (state.ports[.a]?.delayEnabled ?? false)
        )

        let timeReq = PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: port.delayPIID, value: .uint16(UInt16(minutes)))
        let maskReq = PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidDelayDownSetting, value: .uint8(delayMask))

        // Send one property per SET frame in hardware-required order:
        // when enabling, write duration BEFORE enabling mask so firmware doesn't auto-clear an empty timer.
        if enable {
            _ = try await setProperties([timeReq])
            _ = try? await setProperties([maskReq])
        } else {
            _ = try? await setProperties([maskReq])
            _ = try await setProperties([timeReq])
        }

        // Read back hardware timer state to keep UI strictly in sync with charger memory.
        _ = try? await getProperties([
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidDelayDownSetting),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: port.delayPIID),
        ])
    }

    public func setUSBAAlwaysOn(_ enabled: Bool) async throws {
        _ = try await setProperties([
            PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidUsbAAlwaysOn, value: .bool(enabled))
        ])
    }

    public func setScreenTimeout(_ timeout: ScreenTimeout) async throws {
        _ = try await setProperties([
            PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidScreenSaveTime, value: .uint8(timeout.rawValue))
        ])
    }

    public func setScreenLanguage(_ language: ScreenLanguage) async throws {
        _ = try await setProperties([
            PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidScreenLanguage, value: .uint8(language.rawValue))
        ])
    }

    public func setScreenOffWhileIdle(_ enabled: Bool) async throws {
        _ = try await setProperties([
            PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidScreenOffWhileIdle, value: .uint8(enabled ? 1 : 0))
        ])
    }

    public func setScreenDirectionLock(_ locked: Bool) async throws {
        _ = try await setProperties([
            PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidScreenDirectionLock, value: .uint8(locked ? 1 : 0))
        ])
    }

    public func setProtocolSwitchesV1(_ switches: LegacyProtocolSwitches) async throws {
        let encoded = CuktechCodec.encodeProtocolCtrlV1(switches)
        _ = try await setProperties([
            PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidProtocolCtrl, value: .uint8(encoded))
        ])
    }

    public func setProtocolSwitchesV2(_ switches: ExtendedProtocolSwitches) async throws {
        let encoded = CuktechCodec.encodeProtocolCtlExtend(switches)
        _ = try await setProperties([
            PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidProtocolCtlExtend, value: .uint32(encoded))
        ])
    }

    public func resetFactorySettings() async throws {
        _ = try await doAction(siid: CuktechConstants.siidCharger, aiid: CuktechConstants.aiidResetSetting)
        _ = try await refresh()
    }

    public func resetSessionEnergy() async {
        for port in ChargerPort.allCases {
            state.ports[port]?.sessionEnergyWh = 0
        }
        lastEnergyTimestamp = Date()
        await emitState()
    }

    // MARK: - Helpers

    private func integrateSessionEnergy() {
        let now = Date()
        defer { lastEnergyTimestamp = now }
        guard let prev = lastEnergyTimestamp else { return }
        let dtHours = now.timeIntervalSince(prev) / 3600.0
        guard dtHours > 0 && dtHours < 0.05 else { return } // ignore huge jumps after sleep
        for port in ChargerPort.allCases {
            if let power = state.ports[port]?.powerW, power > 0 {
                state.ports[port]?.sessionEnergyWh += power * dtHours
            }
        }
    }

    private func emitState() async {
        let snapshot = state
        await onStateUpdate?(snapshot)
    }
}
