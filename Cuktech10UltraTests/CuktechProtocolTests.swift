import CryptoKit
import XCTest
@testable import Cuktech10Ultra

final class CuktechProtocolTests: XCTestCase {
    // Golden test vectors verified bit-for-bit against Python cryptography.AESCCM & MiBLE Standard Auth reference.
    func testStandardAuthKeyDerivationAndAESCCMGoldenVectors() throws {
        let token = try StandardAuthCrypto.parseTokenHex("0123456789abcdef01234567")
        let appRand = Data(hexString: "101112131415161718191a1b1c1d1e1f")!
        let devRand = Data(hexString: "202122232425262728292a2b2c2d2e2f")!

        let keys = try StandardAuthCrypto.deriveSessionKeys(token: token, appRand: appRand, devRand: devRand)
        XCTAssertEqual(keys.devKey.hexString, "50adf747842759d3c4722fbea6dab4c3")
        XCTAssertEqual(keys.appKey.hexString, "20632d3353e4911ac8eaaaf939fa509c")
        XCTAssertEqual(keys.devIV.hexString, "b33c2a0f")
        XCTAssertEqual(keys.appIV.hexString, "baf1bb3d")

        let devConfirm = StandardAuthCrypto.computeDevConfirm(devKey: keys.devKey, devRand: devRand, appRand: appRand)
        let appConfirm = StandardAuthCrypto.computeAppConfirm(appKey: keys.appKey, appRand: appRand, devRand: devRand)
        XCTAssertEqual(devConfirm.hexString, "a5c0387bb99fc89f3daf404921f63625ade154edd9306c689a0b0f67549063c4")
        XCTAssertEqual(appConfirm.hexString, "dd67970f5918a8d955cc30f8e8e38236bb0e76bae56cf6bf05613170701e571c")
        XCTAssertTrue(StandardAuthCrypto.verifyDevConfirm(devKey: keys.devKey, devRand: devRand, appRand: appRand, devConfirm: devConfirm))

        let cipher = try MscCipher(keys: keys, initialAppCounter: 0)

        let protoEx = try MIoTSpecCodec.encodeProtocolExchange(tid: 1, version: 2)
        XCTAssertEqual(protoEx.hexString, "05200100f0")
        let encProto = try cipher.encryptToDevice(protoEx)
        XCTAssertEqual(encProto.hexString, "00001c79f67321c1076a41")

        let getReq = try MIoTSpecCodec.encodeGetProperties(
            tid: 2,
            properties: [
                PropertyReadReq(siid: 2, piid: 1),
                PropertyReadReq(siid: 2, piid: 2),
                PropertyReadReq(siid: 2, piid: 17),
            ],
            version: 2
        )
        XCTAssertEqual(getReq.hexString, "0f2002000203020100020200021100")
        let encGet = try cipher.encryptToDevice(getReq)
        XCTAssertEqual(encGet.hexString, "0100f2d2e77c0dd1fa9f980b4ca438eccc84e23281")

        // Verify device -> app decryption
        let devPayload = Data(hexString: "0700548b587a7eb6d82fdca68bfc14440321")!
        let decrypted = try cipher.decryptFromDevice(devPayload)
        XCTAssertEqual(decrypted.hexString, "0c2005000001020e00011002")

        // Tampering with ciphertext must fail authentication tag check
        var tampered = devPayload
        tampered[4] ^= 0x01
        XCTAssertThrowsError(try cipher.decryptFromDevice(tampered))
    }

    func testParcelMultiPackAndSinglePackReassembly() throws {
        let payload = Data((0..<40).map { UInt8($0) })
        let frames = MiBLEParcelCodec.splitFrames(payload: payload, dmtu: 18)
        XCTAssertEqual(frames.count, 3)

        let assembler = ParcelAssembler()
        let start = MiBLEParcelCodec.encodeCmdStart(dataType: 0x0C, totalFrames: UInt16(frames.count))
        let (ack0, p0) = try assembler.feed(start)
        XCTAssertEqual(ack0, MiBLEParcelCodec.ackReady)
        XCTAssertNil(p0)

        let (ack1, p1) = try assembler.feed(frames[0])
        XCTAssertNil(ack1)
        XCTAssertNil(p1)

        let (ack2, p2) = try assembler.feed(frames[1])
        XCTAssertNil(ack2)
        XCTAssertNil(p2)

        let (ack3, p3) = try assembler.feed(frames[2])
        XCTAssertEqual(ack3, MiBLEParcelCodec.ackSuccess)
        XCTAssertEqual(p3?.dataType, 0x0C)
        XCTAssertEqual(p3?.payload, payload)

        let single = MiBLEParcelCodec.encodeSinglePack(dataType: 0x00, payload: Data([1, 2, 3]))
        let (sAck, sParcel) = try assembler.feed(single)
        XCTAssertEqual(sAck, MiBLEParcelCodec.ackSingleSuccess)
        XCTAssertEqual(sParcel?.payload, Data([1, 2, 3]))
    }

    func testCuktechBitfieldCodecsAndMiBeacon() {
        let rawPort = CuktechCodec.encodePortInfo(voltageV: 20.0, currentA: 5.0, protocolRaw: 1, status: 1)
        let decoded = CuktechCodec.decodePortInfo(rawPort, port: .c1)
        XCTAssertEqual(decoded.voltageV, 20.0)
        XCTAssertEqual(decoded.currentA, 5.0)
        XCTAssertEqual(decoded.powerW, 100.0)
        XCTAssertFalse(decoded.sharedC3A)

        let rawDual = CuktechCodec.encodeDualProtocol(p1ID: 7, p1PowerW: 100, p2ID: 8, p2PowerW: 35)
        let (c1Proto, c2Proto) = CuktechCodec.decodeDualProtocol(rawDual)
        XCTAssertEqual(c1Proto.name, "PD")
        XCTAssertEqual(c1Proto.powerW, 100)
        XCTAssertEqual(c2Proto.name, "PPS")
        XCTAssertEqual(c2Proto.powerW, 35)

        let ext = ExtendedProtocolSwitches(
            c1PD: true, c1PPS: false, c1UFCS: true,
            c2PD: true, c2PPS: true, c2UFCS: false,
            c3SCP: false, c3UFCS: true,
            aSCP: true, aUFCS: false
        )
        let encodedExt = CuktechCodec.encodeProtocolCtlExtend(ext)
        XCTAssertEqual(CuktechCodec.decodeProtocolCtlExtend(encodedExt), ext)

        // MiBeacon 0xFE95 with MAC flag (bit 4) and PDID 0x660E (26126)
        let adv = Data([0x50, 0x30, 0x0E, 0x66, 0x01, 0x66, 0x55, 0x44, 0x33, 0x22, 0x11])
        let beacon = CuktechCodec.parseMiBeaconFE95(adv)
        XCTAssertEqual(beacon?.pdid, 26126)
        XCTAssertEqual(beacon?.mac, "11:22:33:44:55:66")

        XCTAssertTrue(CuktechCodec.supportsSpecV2("2.1.2_0040"))
        XCTAssertTrue(CuktechCodec.supportsSpecV2("2.1.2_0079"))
        XCTAssertFalse(CuktechCodec.supportsSpecV2("2.1.2_0039"))
    }

    func testChargerStatePropertyApplicationAndXiaomiCloudCrypto() throws {
        var state = ChargerState()
        let rawC1 = CuktechCodec.encodePortInfo(voltageV: 20.0, currentA: 4.5, protocolRaw: 1, status: 1)
        state.applyProperty(PropertyValue(siid: 2, piid: 1, code: 0, value: .uint32(rawC1)))
        state.applyProperty(PropertyValue(siid: 2, piid: 5, code: 0, value: .uint8(SceneMode.turboSingle.rawValue)))
        state.applyProperty(PropertyValue(siid: 1, piid: 4, code: 0, value: .string("2.1.2_0079")))

        XCTAssertEqual(state.ports[.c1]?.powerW, 90.0)
        XCTAssertEqual(state.totalPowerW, 90.0)
        XCTAssertEqual(state.sceneMode, .turboSingle)
        XCTAssertFalse(state.needsWatchdogFirmwareUpdate)

        state.applyProperty(PropertyValue(siid: 2, piid: 8, code: 0, value: .uint8(0)))
        state.applyProperty(PropertyValue(siid: 2, piid: 9, code: 0, value: .uint16(45)))
        XCTAssertEqual(state.ports[.c1]?.delayMinutes, 45)
        XCTAssertEqual(state.ports[.c1]?.delayEnabled, true)
        state.applyProperty(PropertyValue(siid: 2, piid: 9, code: 0, value: .uint16(0)))
        XCTAssertEqual(state.ports[.c1]?.delayMinutes, 0)
        XCTAssertEqual(state.ports[.c1]?.delayEnabled, false)

        XCTAssertEqual(ChargerPort.c1.displayName(in: .vietnamese), "Cổng C1")
        XCTAssertEqual(ChargerPort.c1.displayName(in: .english), "Port C1")
        XCTAssertEqual(ChargerPort.a.displayName(in: .vietnamese), "Cổng USB-A")
        XCTAssertEqual(ChargerPort.a.displayName(in: .english), "USB-A Port")
        XCTAssertEqual(CuktechCodec.formatMetric(0.0, decimals: 1), "0")
        XCTAssertEqual(CuktechCodec.formatMetric(0.0, decimals: 2), "0")
        XCTAssertEqual(CuktechCodec.formatMetric(6.1, decimals: 1), "6.1")
        XCTAssertEqual(CuktechCodec.formatMetric(0.49, decimals: 2), "0.49")
        XCTAssertEqual(CuktechCodec.formatTimerBadge(0, in: .vietnamese), "Tắt")
        XCTAssertEqual(CuktechCodec.formatTimerBadge(0, in: .english), "Off")
        XCTAssertEqual(CuktechCodec.formatTimerBadge(45, in: .vietnamese), "45p")
        XCTAssertEqual(CuktechCodec.formatTimerBadge(45, in: .english), "45m")
        XCTAssertEqual(CuktechCodec.formatTimerBadge(125, in: .english), "2h05")
        XCTAssertEqual(CuktechCodec.formatTimerVerbose(65, in: .vietnamese), "1 giờ 5 phút")
        XCTAssertEqual(CuktechCodec.formatTimerVerbose(65, in: .english), "1 h 5 min")

        // Xiaomi Cloud RC4-1024-drop roundtrip & MD5 uppercase hash
        XCTAssertEqual(XiaomiCloudClient.md5Uppercase("hello"), "5D41402ABC4B2A76B9719D911017C592")
        let rc4Key = Data("0123456789abcdef".utf8)
        let msg = Data("{\"getVirtualModel\":false}".utf8)
        let enc = XiaomiCloudClient.rc4Crypt(key: rc4Key, data: msg)
        let dec = XiaomiCloudClient.rc4Crypt(key: rc4Key, data: enc)
        XCTAssertEqual(dec, msg)
    }

    func testStandardAuthRegistrationCryptoGoldenVectors() throws {
        // Golden vector verified against Python cryptography.hazmat HKDF-SHA256("mible-setup-info", salt=None)
        let sharedSecret = Data(hexString: "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff")!
        let setupKeys = StandardAuthCrypto.deriveSetupKeys(sharedSecret: sharedSecret)
        XCTAssertEqual(setupKeys.tokenHex, "a0ae1bada7c7320f8e0f7167")
        XCTAssertEqual(setupKeys.bindKeyHex, "2947c3dccf0b407c2ad1b17facc1cc95")
        XCTAssertEqual(setupKeys.aKey.hexString, "5c87471190a6004c30bda06d4054634f")

        // Golden vector verified against Python cryptography AESCCM(tag_length=4) & TelinkFlasher SJCL
        let aKey = Data(hexString: "6dbe8f8c87d58e61c2ec29321f42e9ff")!
        let didPT = Data(hexString: "00626c742e332e3132397649356b744455415443")!
        let encryptedDID = try StandardAuthCrypto.encryptRegistrationDID(didPayload: didPT, aKey: aKey)
        XCTAssertEqual(encryptedDID.hexString, "a2bbe65fcc7d13a8aeef2309055c3e2d24cd2f07bd2265cc")

        // ECDH P-256 symmetry for both 64-byte raw (X||Y) and 65-byte X9.63 (04||X||Y)
        let appKey = StandardAuthCrypto.generateRegistrationKeyPair()
        let devKey = StandardAuthCrypto.generateRegistrationKeyPair()
        XCTAssertEqual(appKey.publicKey.rawRepresentation.count, 64)

        let secretApp = try StandardAuthCrypto.computeRegistrationSharedSecret(
            privateKey: appKey,
            remotePublicKeyData: devKey.publicKey.rawRepresentation
        )
        let secretDev = try StandardAuthCrypto.computeRegistrationSharedSecret(
            privateKey: devKey,
            remotePublicKeyData: appKey.publicKey.x963Representation
        )
        XCTAssertEqual(secretApp, secretDev)
        XCTAssertEqual(StandardAuthCrypto.deriveSetupKeys(sharedSecret: secretApp), StandardAuthCrypto.deriveSetupKeys(sharedSecret: secretDev))

        // Generated offline DID payload structure: 0x00 + "blt.3." + 13 alphanumeric chars = 20B
        let generatedDID = try StandardAuthCrypto.generateOfflineDIDPayload()
        XCTAssertEqual(generatedDID.count, 20)
        XCTAssertEqual(generatedDID[0], 0x00)
        XCTAssertEqual(String(decoding: generatedDID[1..<7], as: UTF8.self), "blt.3.")
    }

    func testOfflinePairerFullHandshakeAndRejection() {
        let exp = expectation(description: "Offline pairing handshake and rejection")
        Task {
            do {
                // 1. Successful end-to-end mocked BLE Standard Auth Registration handshake
                let mockSuccess = MockRegistrationBLETransport(rejectOnRegStart: false)
                let pairer = CuktechOfflinePairer(
                    transport: mockSuccess,
                    handshakeTimeout: 4.0,
                    pubKeyConfirmTimeout: 4.0,
                    verifyTimeout: 4.0
                )
                let result = try await pairer.pair()

                let expectedToken = await mockSuccess.expectedDerivedTokenHex
                XCTAssertEqual(result.tokenHex, expectedToken)
                XCTAssertEqual(result.tokenHex.count, 24)
                XCTAssertEqual(result.mac, "AA:BB:CC:DD:EE:FF")
                XCTAssertEqual(result.firmwareRevision, "2.1.2_0079")
                XCTAssertTrue(result.didString.hasPrefix("blt.3."))
                XCTAssertFalse(result.logs.isEmpty)

                // 2. Early rejection (12 00 00 00 on 0010) must fail fast with rejectedByCharger
                let mockReject = MockRegistrationBLETransport(rejectOnRegStart: true)
                let rejectPairer = CuktechOfflinePairer(
                    transport: mockReject,
                    handshakeTimeout: 4.0,
                    pubKeyConfirmTimeout: 4.0,
                    verifyTimeout: 4.0
                )
                do {
                    _ = try await rejectPairer.pair()
                    XCTFail("Expected rejectedByCharger error")
                } catch let err as OfflinePairingError {
                    if case .rejectedByCharger(let hex, let logs) = err {
                        XCTAssertEqual(hex, "12000000")
                        XCTAssertFalse(logs.isEmpty)
                    } else {
                        XCTFail("Unexpected OfflinePairingError: \(err)")
                    }
                }
            } catch {
                XCTFail("Unexpected error in offline pairer test: \(error)")
            }
            exp.fulfill()
        }
        wait(for: [exp], timeout: 15.0)
    }
}

/// In-memory BLETransport simulating a CUKTECH 10 Ultra charger executing MiBLE Standard Auth Registration (`0010`/`0019`).
private actor MockRegistrationBLETransport: BLETransport {
    private let rejectOnRegStart: Bool
    private let devKeyPair = StandardAuthCrypto.generateRegistrationKeyPair()
    private var _connected = false
    private let mockID = UUID()
    private var notifyHandlers: [String: @Sendable (Data) -> Void] = [:]
    private let inboundAssembler = ParcelAssembler()
    private var derivedSetupKeys: MiBLESetupKeys?
    private var didDecryptedOK = false
    private var pendingOutboundFrames: [Data] = []

    var expectedDerivedTokenHex: String? { derivedSetupKeys?.tokenHex }

    init(rejectOnRegStart: Bool) {
        self.rejectOnRegStart = rejectOnRegStart
    }

    var isConnected: Bool { _connected }
    var resolvedPeripheralID: UUID? { mockID }
    var resolvedMAC: String? { "AA:BB:CC:DD:EE:FF" }

    func setDisconnectHandler(_ handler: (@Sendable () async -> Void)?) async {}

    func connect() async throws {
        _connected = true
    }

    func disconnect() async {
        _connected = false
    }

    func readCharacteristic(uuid: String) async throws -> Data {
        if uuid.uppercased() == CuktechConstants.charFirmware.uppercased() {
            return Data("2.1.2_0079".utf8)
        }
        return Data()
    }

    func startNotify(uuid: String, handler: @escaping @Sendable (Data) -> Void) async throws {
        notifyHandlers[uuid.uppercased()] = handler
    }

    func stopNotify(uuid: String) async {
        notifyHandlers.removeValue(forKey: uuid.uppercased())
    }

    func writeCharacteristic(uuid: String, data: Data, withResponse: Bool) async throws {
        let key = uuid.uppercased()
        if key == CuktechConstants.charAuthCtrl.uppercased() {
            await handleCtrlWrite(data)
        } else if key == CuktechConstants.charAuthData.uppercased() {
            await handleDataWrite(data)
        }
    }

    private func emit(uuid: String, data: Data) {
        if let handler = notifyHandlers[uuid.uppercased()] {
            handler(data)
        }
    }

    private func sendParcelToApp(dataType: UInt8, payload: Data) {
        let frames = MiBLEParcelCodec.splitFrames(payload: payload, dmtu: 18)
        pendingOutboundFrames = frames
        let start = MiBLEParcelCodec.encodeCmdStart(dataType: dataType, totalFrames: UInt16(frames.count))
        emit(uuid: CuktechConstants.charAuthData, data: start)
    }

    private func handleCtrlWrite(_ data: Data) async {
        if data == CuktechConstants.authCmdGetInfo {
            // Unbound charger responds with 4-byte capability header (01 00 00 00) on parcel 0x00
            sendParcelToApp(dataType: CuktechConstants.parcelTypeRegInfo, payload: Data([0x01, 0x00, 0x00, 0x00]))
        } else if data == CuktechConstants.authCmdRegStart {
            if rejectOnRegStart {
                emit(uuid: CuktechConstants.charAuthCtrl, data: Data([0x12, 0x00, 0x00, 0x00]))
            }
        } else if data == CuktechConstants.authCmdRegVerify {
            let rsp: Data = didDecryptedOK ? Data([0x11, 0x00, 0x00, 0x00]) : Data([0x12, 0x00, 0x00, 0x00])
            emit(uuid: CuktechConstants.charAuthCtrl, data: rsp)
        }
    }

    private func handleDataWrite(_ data: Data) async {
        // App ACK ready -> flush queued frames from charger to app
        if data == MiBLEParcelCodec.ackReady {
            let frames = pendingOutboundFrames
            pendingOutboundFrames = []
            for frame in frames {
                emit(uuid: CuktechConstants.charAuthData, data: frame)
            }
            return
        }
        if data == MiBLEParcelCodec.ackSuccess {
            return
        }

        if let (ack, parcel) = try? inboundAssembler.feed(data) {
            if let ack {
                emit(uuid: CuktechConstants.charAuthData, data: ack)
            }
            if let parcel {
                if parcel.dataType == CuktechConstants.parcelTypeRegPubKey {
                    if let shared = try? StandardAuthCrypto.computeRegistrationSharedSecret(
                        privateKey: devKeyPair,
                        remotePublicKeyData: parcel.payload
                    ) {
                        derivedSetupKeys = StandardAuthCrypto.deriveSetupKeys(sharedSecret: shared)
                        sendParcelToApp(
                            dataType: CuktechConstants.parcelTypeRegPubKey,
                            payload: devKeyPair.publicKey.rawRepresentation
                        )
                    }
                } else if parcel.dataType == CuktechConstants.parcelTypeRegDID, let keys = derivedSetupKeys {
                    if let ccm = try? AES128CCM(key: keys.aKey, tagLength: 4),
                       let pt = try? ccm.decrypt(
                           nonce: StandardAuthCrypto.setupDIDNonce,
                           ciphertextWithTag: parcel.payload,
                           aad: StandardAuthCrypto.setupDIDAAD
                       ),
                       pt.count >= 7,
                       pt[0] == 0x00,
                       String(decoding: pt[1..<7], as: UTF8.self) == "blt.3." {
                        didDecryptedOK = true
                    }
                }
            }
        }
    }
}
