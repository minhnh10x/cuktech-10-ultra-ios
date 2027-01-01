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
}
