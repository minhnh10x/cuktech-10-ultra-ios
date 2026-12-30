import Foundation

/// Full protocol-level simulated Cuktech 10 Ultra (`AD1204U`) BLE peripheral.
/// Exercises the exact same MiBLE Parcel + Standard Auth HKDF/HMAC/AES-128-CCM + MIoT Spec v2 pipeline
/// as real hardware so users can test the app offline without a physical charger nearby.
public actor MockChargerTransport: BLETransport {
    public static let defaultDemoToken = "0123456789abcdef01234567"

    private let tokenData: Data
    private var connectedFlag = false
    private var notifyCallbacks: [String: @Sendable (Data) -> Void] = [:]
    private var disconnectHandler: (@Sendable () async -> Void)?

    private var authAssembler = ParcelAssembler()
    private var specAssembler = ParcelAssembler()
    private var sessionKeys: MiBLESessionKeys?
    private var devCounter: UInt16 = 0
    private var appRand = Data()
    private var devRand = Data()

    // Simulated charger registers
    private var state = ChargerState()
    private var telemetryTask: Task<Void, Never>?

    public init(tokenHex: String = MockChargerTransport.defaultDemoToken) {
        self.tokenData = (try? StandardAuthCrypto.parseTokenHex(tokenHex))
            ?? Data(hexString: MockChargerTransport.defaultDemoToken)!
        self.state.manufacturer = "CUKTECH"
        self.state.model = "njcuk.fitting.ad1204"
        self.state.serialNumber = "AD1204U-CN-DEMO"
        self.state.firmwareRevision = "2.1.2_0079"
        self.state.mockMode = true
        self.state.sceneMode = .aiSmart
        self.state.screenSaveTime = .min5
        self.state.screenLanguage = .chinese
        self.state.ports[.c1]?.voltageV = 20.0
        self.state.ports[.c1]?.currentA = 3.2
        self.state.ports[.c1]?.powerW = 64.0
        self.state.ports[.c1]?.status = 1
        self.state.ports[.c1]?.protocolName = "PD"
        self.state.ports[.c1]?.protocolPowerW = 100
        self.state.ports[.c2]?.voltageV = 9.0
        self.state.ports[.c2]?.currentA = 2.8
        self.state.ports[.c2]?.powerW = 25.2
        self.state.ports[.c2]?.status = 1
        self.state.ports[.c2]?.protocolName = "PPS"
        self.state.ports[.c2]?.protocolPowerW = 35
        self.state.ports[.c3]?.voltageV = 5.0
        self.state.ports[.c3]?.currentA = 0.0
        self.state.ports[.c3]?.powerW = 0.0
        self.state.ports[.c3]?.status = 0
        self.state.ports[.c3]?.protocolName = "NONE"
        self.state.ports[.a]?.voltageV = 5.0
        self.state.ports[.a]?.currentA = 0.4
        self.state.ports[.a]?.powerW = 2.0
        self.state.ports[.a]?.status = 1
        self.state.ports[.a]?.protocolName = "5V"
        self.state.ports[.a]?.protocolPowerW = 5
    }

    public var isConnected: Bool { connectedFlag }
    public var resolvedPeripheralID: UUID? { UUID(uuidString: "10101010-AD12-0400-660E-000000000001") }

    public func setDisconnectHandler(_ handler: (@Sendable () async -> Void)?) {
        self.disconnectHandler = handler
    }

    public func connect() async throws {
        try? await Task.sleep(nanoseconds: 150_000_000)
        connectedFlag = true
        authAssembler.reset()
        specAssembler.reset()
        sessionKeys = nil
        devCounter = 0
    }

    public func disconnect() async {
        telemetryTask?.cancel()
        telemetryTask = nil
        connectedFlag = false
        notifyCallbacks.removeAll()
        sessionKeys = nil
    }

    public func readCharacteristic(uuid: String) async throws -> Data {
        if uuid.uppercased() == CuktechConstants.charFirmware {
            return Data(state.firmwareRevision.utf8)
        }
        return Data()
    }

    public func startNotify(uuid: String, handler: @escaping @Sendable (Data) -> Void) async throws {
        notifyCallbacks[uuid.uppercased()] = handler
    }

    public func stopNotify(uuid: String) async {
        notifyCallbacks.removeValue(forKey: uuid.uppercased())
    }

    public func writeCharacteristic(uuid: String, data: Data, withResponse: Bool) async throws {
        let key = uuid.uppercased()
        switch key {
        case CuktechConstants.charAuthCtrl:
            // Client sent 24 00 00 00 -> ready for app_rand on 0019
            break

        case CuktechConstants.charAuthData:
            if data.count >= 4, data[0] == 0x00, data[1] == 0x00, (data[2] == 0x01 || data[2] == 0x03) {
                return
            }
            let (ack, parcel) = try authAssembler.feed(data)
            if let ack {
                emitNotify(CuktechConstants.charAuthData, data: ack)
            }
            if let parcel {
                try await handleAuthParcel(parcel)
            }

        case CuktechConstants.charSpecCmd:
            if data.count >= 4, data[0] == 0x00, data[1] == 0x00, (data[2] == 0x01 || data[2] == 0x03) {
                return
            }
            let (ack, parcel) = try specAssembler.feed(data)
            if let ack {
                emitNotify(CuktechConstants.charSpecCmd, data: ack)
            }
            if let parcel {
                try await handleSpecParcel(parcel)
            }

        default:
            break
        }
    }

    // MARK: - Protocol Simulation

    private func handleAuthParcel(_ parcel: ReceivedParcel) async throws {
        if parcel.dataType == CuktechConstants.parcelTypeAppRand {
            appRand = parcel.payload
            devRand = try StandardAuthCrypto.generateAppRand()
            let keys = try StandardAuthCrypto.deriveSessionKeys(token: tokenData, appRand: appRand, devRand: devRand)
            sessionKeys = keys
            let devConfirm = StandardAuthCrypto.computeDevConfirm(devKey: keys.devKey, devRand: devRand, appRand: appRand)
            await sendParcel(uuid: CuktechConstants.charAuthData, dataType: CuktechConstants.parcelTypeDevRand, payload: devRand)
            await sendParcel(uuid: CuktechConstants.charAuthData, dataType: CuktechConstants.parcelTypeDevConfirm, payload: devConfirm)
        } else if parcel.dataType == CuktechConstants.parcelTypeAppConfirm {
            guard let keys = sessionKeys else { return }
            let expected = StandardAuthCrypto.computeAppConfirm(appKey: keys.appKey, appRand: appRand, devRand: devRand)
            if parcel.payload == expected {
                emitNotify(CuktechConstants.charAuthCtrl, data: Data([0x21, 0x00, 0x00, 0x00]))
            } else {
                emitNotify(CuktechConstants.charAuthCtrl, data: Data([0x23, 0x00, 0x00, 0x00]))
            }
        }
    }

    private func handleSpecParcel(_ parcel: ReceivedParcel) async throws {
        guard let keys = sessionKeys else { return }
        let appCCM = try AES128CCM(key: keys.appKey, tagLength: 4)
        let counterLo = parcel.payload.prefix(2)
        let ct = Data(parcel.payload.dropFirst(2))
        var nonce = Data(capacity: 12)
        nonce.append(keys.appIV)
        nonce.append(contentsOf: [0, 0, 0, 0])
        nonce.append(counterLo)
        nonce.append(contentsOf: [0, 0])
        let plaintext = try appCCM.decrypt(nonce: nonce, ciphertextWithTag: ct)
        let frame = try MIoTSpecCodec.decodeFrame(plaintext)

        let responsePlain: Data
        switch frame.opcode {
        case .protocolExchange:
            responsePlain = try MIoTSpecCodec.encodeProtocolExchange(tid: frame.tid, version: 2)

        case .getProperties:
            responsePlain = encodeGetResponse(tid: frame.tid, rawBody: frame.rawPayload)

        case .setProperties:
            responsePlain = encodeSetResponse(tid: frame.tid, rawBody: frame.rawPayload)

        case .action:
            // Action 2.1: Reset defaults
            state.sceneMode = .aiSmart
            state.screenSaveTime = .min5
            state.screenLanguage = .chinese
            state.usbAAlwaysOn = false
            state.screenOffWhileIdle = false
            state.screenDirectionLock = false
            for p in ChargerPort.allCases {
                state.ports[p]?.enabled = true
                state.ports[p]?.delayEnabled = false
                state.ports[p]?.delayMinutes = 0
            }
            var body = Data([0x00, 0x00, 0x00])
            responsePlain = buildRawSpecFrame(version: 2, tid: frame.tid, opcode: .actionRsp, body: &body)

        default:
            return
        }

        let encrypted = try encryptFromMockDevice(responsePlain, keys: keys)
        await sendParcel(uuid: CuktechConstants.charSpecCmd, dataType: CuktechConstants.parcelTypeSpec, payload: encrypted)
    }

    private func encodeGetResponse(tid: UInt16, rawBody: Data) -> Data {
        guard !rawBody.isEmpty else { return Data() }
        let count = Int(rawBody[0])
        var offset = 1
        var outBody = Data([UInt8(count)])
        for _ in 0..<count {
            guard offset + 3 <= rawBody.count else { break }
            let siid = rawBody[offset]
            let piid = UInt16(rawBody[offset + 1]) | (UInt16(rawBody[offset + 2]) << 8)
            offset += 3

            outBody.append(siid)
            appendUInt16LE(piid, to: &outBody)
            if let val = readSimulatedProperty(siid: siid, piid: piid) {
                appendUInt16LE(0, to: &outBody) // code = 0
                let encoded = MIoTSpecCodec.encodeValue(val)
                let typeLen = (UInt16(val.valueType.rawValue & 0x0F) << 12) | UInt16(encoded.count & 0x0FFF)
                appendUInt16LE(typeLen, to: &outBody)
                outBody.append(encoded)
            } else {
                appendUInt16LE(UInt16(bitPattern: -4001), to: &outBody)
            }
        }
        return buildRawSpecFrame(version: 2, tid: tid, opcode: .getPropertiesRsp, body: &outBody)
    }

    private func encodeSetResponse(tid: UInt16, rawBody: Data) -> Data {
        guard !rawBody.isEmpty else { return Data() }
        let count = Int(rawBody[0])
        var offset = 1
        var outBody = Data([UInt8(count)])

        for _ in 0..<count {
            guard offset + 5 <= rawBody.count else { break }
            let siid = rawBody[offset]
            let piid = UInt16(rawBody[offset + 1]) | (UInt16(rawBody[offset + 2]) << 8)
            let typeLen = UInt16(rawBody[offset + 3]) | (UInt16(rawBody[offset + 4]) << 8)
            offset += 5
            let typeID = UInt8((typeLen >> 12) & 0x0F)
            let vlen = Int(typeLen & 0x0FFF)
            guard offset + vlen <= rawBody.count else { break }
            let vdata = Data(rawBody[offset..<(offset + vlen)])
            offset += vlen

            if let vtype = SpecValueType(rawValue: typeID),
               let val = try? MIoTSpecCodec.decodeValue(type: vtype, raw: vdata) {
                applySimulatedWrite(siid: siid, piid: piid, value: val)
            }
            outBody.append(siid)
            appendUInt16LE(piid, to: &outBody)
            appendUInt16LE(0, to: &outBody) // code = 0
        }
        return buildRawSpecFrame(version: 2, tid: tid, opcode: .setPropertiesRsp, body: &outBody)
    }

    private func readSimulatedProperty(siid: UInt8, piid: UInt16) -> SpecValue? {
        if siid == CuktechConstants.siidDeviceInfo {
            switch piid {
            case CuktechConstants.piidManufacturer: return .string(state.manufacturer)
            case CuktechConstants.piidModel: return .string(state.model)
            case CuktechConstants.piidSerialNumber: return .string(state.serialNumber)
            case CuktechConstants.piidFirmwareRevision: return .string(state.firmwareRevision)
            default: return nil
            }
        }
        guard siid == CuktechConstants.siidCharger else { return nil }
        switch piid {
        case CuktechConstants.piidPortInfoC1: return .uint32(encodedPort(.c1))
        case CuktechConstants.piidPortInfoC2: return .uint32(encodedPort(.c2))
        case CuktechConstants.piidPortInfoC3: return .uint32(encodedPort(.c3))
        case CuktechConstants.piidPortInfoA: return .uint32(encodedPort(.a))
        case CuktechConstants.piidSceneMode: return .uint8(state.sceneMode.rawValue)
        case CuktechConstants.piidScreenSaveTime: return .uint8(state.screenSaveTime.rawValue)
        case CuktechConstants.piidProtocolCtrl: return .uint8(CuktechCodec.encodeProtocolCtrlV1(state.protocolV1))
        case CuktechConstants.piidDelayDownSetting:
            return .uint8(CuktechCodec.encodePortMask(
                c1: state.ports[.c1]?.delayEnabled ?? false,
                c2: state.ports[.c2]?.delayEnabled ?? false,
                c3: state.ports[.c3]?.delayEnabled ?? false,
                a: state.ports[.a]?.delayEnabled ?? false
            ))
        case CuktechConstants.piidDelayTimeC1: return .uint16(UInt16(state.ports[.c1]?.delayMinutes ?? 0))
        case CuktechConstants.piidDelayTimeC2: return .uint16(UInt16(state.ports[.c2]?.delayMinutes ?? 0))
        case CuktechConstants.piidDelayTimeC3: return .uint16(UInt16(state.ports[.c3]?.delayMinutes ?? 0))
        case CuktechConstants.piidDelayTimeA: return .uint16(UInt16(state.ports[.a]?.delayMinutes ?? 0))
        case CuktechConstants.piidScreenLanguage: return .uint8(state.screenLanguage.rawValue)
        case CuktechConstants.piidUsbAAlwaysOn: return .bool(state.usbAAlwaysOn)
        case CuktechConstants.piidPortCtrl:
            return .uint8(CuktechCodec.encodePortMask(
                c1: state.ports[.c1]?.enabled ?? true,
                c2: state.ports[.c2]?.enabled ?? true,
                c3: state.ports[.c3]?.enabled ?? true,
                a: state.ports[.a]?.enabled ?? true
            ))
        case CuktechConstants.piidC1C2Protocol:
            return .uint32(CuktechCodec.encodeDualProtocol(
                p1ID: (state.ports[.c1]?.enabled ?? true) ? 7 : 0,
                p1PowerW: (state.ports[.c1]?.enabled ?? true) ? 100 : 0,
                p2ID: (state.ports[.c2]?.enabled ?? true) ? 8 : 0,
                p2PowerW: (state.ports[.c2]?.enabled ?? true) ? 35 : 0
            ))
        case CuktechConstants.piidC3AProtocol:
            return .uint32(CuktechCodec.encodeDualProtocol(
                p1ID: 0,
                p1PowerW: 0,
                p2ID: (state.ports[.a]?.enabled ?? true) ? 1 : 0,
                p2PowerW: (state.ports[.a]?.enabled ?? true) ? 5 : 0
            ))
        case CuktechConstants.piidScreenOffWhileIdle: return .uint8(state.screenOffWhileIdle ? 1 : 0)
        case CuktechConstants.piidScreenDirectionLock: return .uint8(state.screenDirectionLock ? 1 : 0)
        case CuktechConstants.piidProtocolCtlExtend: return .uint32(CuktechCodec.encodeProtocolCtlExtend(state.protocolV2))
        default: return nil
        }
    }

    private func applySimulatedWrite(siid: UInt8, piid: UInt16, value: SpecValue) {
        if siid == CuktechConstants.siidCharger && piid == CuktechConstants.piidEnter {
            startLivePushLoop()
            return
        }
        state.applyProperty(PropertyValue(siid: siid, piid: piid, code: 0, value: value))
        // Reflect disabled ports immediately as 0V/0A
        for port in ChargerPort.allCases {
            if state.ports[port]?.enabled == false {
                state.ports[port]?.voltageV = 0
                state.ports[port]?.currentA = 0
                state.ports[port]?.powerW = 0
                state.ports[port]?.status = 0
            } else if port == .c1 && (state.ports[.c1]?.status == 0) {
                state.ports[.c1]?.voltageV = 20.0
                state.ports[.c1]?.currentA = 3.2
                state.ports[.c1]?.powerW = 64.0
                state.ports[.c1]?.status = 1
            } else if port == .c2 && (state.ports[.c2]?.status == 0) {
                state.ports[.c2]?.voltageV = 9.0
                state.ports[.c2]?.currentA = 2.8
                state.ports[.c2]?.powerW = 25.2
                state.ports[.c2]?.status = 1
            } else if port == .a && (state.ports[.a]?.status == 0) {
                state.ports[.a]?.voltageV = 5.0
                state.ports[.a]?.currentA = 0.4
                state.ports[.a]?.powerW = 2.0
                state.ports[.a]?.status = 1
            }
        }
    }

    private func startLivePushLoop() {
        telemetryTask?.cancel()
        telemetryTask = Task {
            var tick = 0
            while !Task.isCancelled && connectedFlag {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled, connectedFlag, let keys = sessionKeys else { break }
                tick += 1
                // Gently modulate current on C1 & C2 for realistic live telemetry curves
                if state.ports[.c1]?.enabled == true {
                    let baseI = state.sceneMode == .turboSingle ? 4.8 : (state.sceneMode == .balanced ? 3.2 : 3.4)
                    let jitter = sin(Double(tick) * 0.45) * 0.3
                    state.ports[.c1]?.voltageV = 20.0
                    state.ports[.c1]?.currentA = max(0.5, ((baseI + jitter) * 10).rounded() / 10)
                    state.ports[.c1]?.powerW = ((20.0 * (state.ports[.c1]?.currentA ?? 0)) * 10).rounded() / 10
                    state.ports[.c1]?.status = 1
                }
                if state.ports[.c2]?.enabled == true {
                    let baseI = state.sceneMode == .balanced ? 2.6 : 2.9
                    let jitter = cos(Double(tick) * 0.35) * 0.2
                    state.ports[.c2]?.voltageV = 9.0
                    state.ports[.c2]?.currentA = max(0.3, ((baseI + jitter) * 10).rounded() / 10)
                    state.ports[.c2]?.powerW = ((9.0 * (state.ports[.c2]?.currentA ?? 0)) * 10).rounded() / 10
                    state.ports[.c2]?.status = 1
                }

                // Emit unsolicited 001B properties_changed frame for C1 & C2
                var body = Data([2])
                for (piid, port) in [(CuktechConstants.piidPortInfoC1, ChargerPort.c1), (CuktechConstants.piidPortInfoC2, ChargerPort.c2)] {
                    body.append(CuktechConstants.siidCharger)
                    appendUInt16LE(piid, to: &body)
                    let val = SpecValue.uint32(encodedPort(port))
                    let enc = MIoTSpecCodec.encodeValue(val)
                    let typeLen = (UInt16(val.valueType.rawValue & 0x0F) << 12) | UInt16(enc.count & 0x0FFF)
                    appendUInt16LE(typeLen, to: &body)
                    body.append(enc)
                }
                let frame = buildRawSpecFrame(version: 2, tid: UInt16(tick & 0xFFFF), opcode: .propertiesChanged, body: &body)
                if let encrypted = try? encryptFromMockDevice(frame, keys: keys) {
                    await sendParcel(uuid: CuktechConstants.charSpecNotify, dataType: CuktechConstants.parcelTypeSpec, payload: encrypted)
                }
            }
        }
    }

    private func encodedPort(_ port: ChargerPort) -> UInt32 {
        let p = state.ports[port] ?? PortTelemetry(port: port)
        return CuktechCodec.encodePortInfo(
            voltageV: p.enabled ? p.voltageV : 0,
            currentA: p.enabled ? p.currentA : 0,
            protocolRaw: p.enabled ? 1 : 0,
            status: p.enabled ? p.status : 0
        )
    }

    private func encryptFromMockDevice(_ plaintext: Data, keys: MiBLESessionKeys) throws -> Data {
        let counter = devCounter
        devCounter &+= 1
        var cLE = counter.littleEndian
        let counterBytes = withUnsafeBytes(of: &cLE) { Data($0) }
        var nonce = Data(capacity: 12)
        nonce.append(keys.devIV)
        nonce.append(contentsOf: [0, 0, 0, 0])
        nonce.append(counterBytes)
        nonce.append(contentsOf: [0, 0])
        let devCCM = try AES128CCM(key: keys.devKey, tagLength: 4)
        let ctWithTag = try devCCM.encrypt(nonce: nonce, plaintext: plaintext)
        var out = Data(capacity: 2 + ctWithTag.count)
        out.append(counterBytes)
        out.append(ctWithTag)
        return out
    }

    private func sendParcel(uuid: String, dataType: UInt8, payload: Data) async {
        let frames = MiBLEParcelCodec.splitFrames(payload: payload)
        let cmd = MiBLEParcelCodec.encodeCmdStart(dataType: dataType, totalFrames: UInt16(frames.count))
        emitNotify(uuid, data: cmd)
        try? await Task.sleep(nanoseconds: 5_000_000)
        for frame in frames {
            emitNotify(uuid, data: frame)
            try? await Task.sleep(nanoseconds: 3_000_000)
        }
    }

    private func emitNotify(_ uuid: String, data: Data) {
        if let cb = notifyCallbacks[uuid.uppercased()] {
            cb(data)
        }
    }

    private func buildRawSpecFrame(version: UInt8, tid: UInt16, opcode: SpecOpcode, body: inout Data) -> Data {
        let totalLen = 5 + body.count
        let header = (UInt16(version & 0x0F) << 12) | UInt16(totalLen & 0x0FFF)
        var out = Data(capacity: totalLen)
        appendUInt16LE(header, to: &out)
        appendUInt16LE(tid, to: &out)
        out.append(opcode.rawValue)
        out.append(body)
        return out
    }

    private func appendUInt16LE(_ value: UInt16, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
}
