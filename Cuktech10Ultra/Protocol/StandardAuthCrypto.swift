import CryptoKit
import Foundation
import Security

/// Errors raised during MiBLE Standard Auth key derivation, confirmation, or session encryption.
public enum MiBLECryptoError: Error, LocalizedError {
    case invalidTokenHex
    case invalidTokenLength(Int)
    case invalidRandomLength(app: Int, dev: Int)
    case randomGenerationFailed
    case invalidPublicKeyLength(Int)
    case keyAgreementFailed(String)
    case confirmationMismatch
    case payloadTooShort(Int)
    case cipherFailure(String)

    public var errorDescription: String? {
        switch self {
        case .invalidTokenHex:
            return "Token không hợp lệ (phải là chuỗi thập lục phân 24 ký tự)"
        case .invalidTokenLength(let n):
            return "Độ dài BLE Token không đúng: cần 12 hoặc 16 byte (nhận được \(n) byte)"
        case .invalidRandomLength(let app, let dev):
            return "app_rand (\(app)B) và dev_rand (\(dev)B) phải có đúng 16 byte"
        case .randomGenerationFailed:
            return "Không thể tạo số ngẫu nhiên an toàn cho bắt tay BLE"
        case .invalidPublicKeyLength(let n):
            return "Khóa công khai ECDH P-256 từ củ sạc không hợp lệ (\(n) byte)"
        case .keyAgreementFailed(let msg):
            return "Trao đổi khóa ECDH P-256 thất bại: \(msg)"
        case .confirmationMismatch:
            return "Xác thực HMAC thất bại — kiểm tra lại 12-byte BLE Token (24 ký tự hex) của củ sạc"
        case .payloadTooShort(let n):
            return "Gói tin mã hóa quá ngắn (\(n) byte)"
        case .cipherFailure(let msg):
            return "Lỗi mã hóa AES-128-CCM: \(msg)"
        }
    }
}

/// 64-byte HKDF-SHA256 output sliced according to MiBLE Standard Auth Login (`mible-login-info`).
public struct MiBLESessionKeys: Equatable, Sendable {
    public let devKey: Data   // okm[0..<16]  device -> app
    public let appKey: Data   // okm[16..<32] app -> device
    public let devIV: Data    // okm[32..<36] device -> app 4-byte IV prefix
    public let appIV: Data    // okm[36..<40] app -> device 4-byte IV prefix
    public let extra: Data    // okm[40..<64] reserved 24 bytes
}

/// 64-byte HKDF-SHA256 output sliced according to MiBLE Standard Auth Registration (`mible-setup-info`).
public struct MiBLESetupKeys: Equatable, Sendable {
    public let token: Data    // okm[0..<12]  12-byte permanent BLE token (24 hex chars)
    public let bindKey: Data  // okm[12..<28] 16-byte MiBeacon bind key
    public let aKey: Data     // okm[28..<44] 16-byte AES-128-CCM key for encrypting devID
    public let extra: Data    // okm[44..<64] reserved 20 bytes

    public var tokenHex: String { token.hexString }
    public var bindKeyHex: String { bindKey.hexString }
}

public enum StandardAuthCrypto {
    public static let loginHKDFInfo = Data("mible-login-info".utf8)
    public static let setupHKDFInfo = Data("mible-setup-info".utf8)
    public static let setupDIDNonce = Data([0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x1B])
    public static let setupDIDAAD = Data("devID".utf8)
    public static let micTagLength = 4

    /// Parse a hex-encoded MiBLE device token (12 bytes = 24 hex chars, or 16 bytes = 32 hex chars).
    public static func parseTokenHex(_ tokenHex: String) throws -> Data {
        let cleaned = tokenHex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard let raw = Data(hexString: cleaned) else {
            throw MiBLECryptoError.invalidTokenHex
        }
        guard raw.count == 12 || raw.count == 16 else {
            throw MiBLECryptoError.invalidTokenLength(raw.count)
        }
        return raw
    }

    /// Generate 16 cryptographically secure random bytes for `app_rand`.
    public static func generateAppRand() throws -> Data {
        var bytes = [UInt8](repeating: 0, count: 16)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw MiBLECryptoError.randomGenerationFailed
        }
        return Data(bytes)
    }

    // MARK: - Offline Standard Auth Registration (ECDH P-256 + mible-setup-info)

    /// Generates an ephemeral P-256 key pair for MiBLE Standard Auth registration.
    /// `publicKey.rawRepresentation` is the 64-byte raw `X || Y` coordinate format expected on characteristic `0019` (parcel `0x03`).
    public static func generateRegistrationKeyPair() -> P256.KeyAgreement.PrivateKey {
        P256.KeyAgreement.PrivateKey()
    }

    /// Computes the 32-byte ECDH P-256 shared secret from the app's private key and the charger's 64-byte raw `X || Y` (or 65-byte `04 || X || Y`) public key.
    public static func computeRegistrationSharedSecret(
        privateKey: P256.KeyAgreement.PrivateKey,
        remotePublicKeyData: Data
    ) throws -> Data {
        let remoteKey: P256.KeyAgreement.PublicKey
        do {
            if remotePublicKeyData.count == 64 {
                remoteKey = try P256.KeyAgreement.PublicKey(rawRepresentation: remotePublicKeyData)
            } else if remotePublicKeyData.count == 65, remotePublicKeyData.first == 0x04 {
                remoteKey = try P256.KeyAgreement.PublicKey(x963Representation: remotePublicKeyData)
            } else {
                throw MiBLECryptoError.invalidPublicKeyLength(remotePublicKeyData.count)
            }
            let secret = try privateKey.sharedSecretFromKeyAgreement(with: remoteKey)
            return secret.withUnsafeBytes { Data($0) }
        } catch let err as MiBLECryptoError {
            throw err
        } catch {
            throw MiBLECryptoError.keyAgreementFailed(error.localizedDescription)
        }
    }

    /// Derives 64-byte setup keys via HKDF-SHA256(ikm=sharedSecret, salt=empty, info="mible-setup-info").
    public static func deriveSetupKeys(sharedSecret: Data) -> MiBLESetupKeys {
        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: sharedSecret),
            salt: Data(),
            info: setupHKDFInfo,
            outputByteCount: 64
        )
        let okm = derived.withUnsafeBytes { Data($0) }
        return MiBLESetupKeys(
            token: Data(okm[0..<12]),
            bindKey: Data(okm[12..<28]),
            aKey: Data(okm[28..<44]),
            extra: Data(okm[44..<64])
        )
    }

    /// Builds a 20-byte MiBLE Standard Auth DID payload (`0x00 || "blt.3." || 13 alphanumeric chars`).
    /// If the charger already reported an existing DID in `CMD_GET_INFO` (bytes after the 4-byte header), callers can reuse that directly.
    public static func generateOfflineDIDPayload() throws -> Data {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789".utf8)
        var randBytes = [UInt8](repeating: 0, count: 13)
        let status = SecRandomCopyBytes(kSecRandomDefault, randBytes.count, &randBytes)
        guard status == errSecSuccess else {
            throw MiBLECryptoError.randomGenerationFailed
        }
        var payload = Data(capacity: 20)
        payload.append(0x00)
        payload.append(contentsOf: "blt.3.".utf8)
        for byte in randBytes {
            payload.append(alphabet[Int(byte) % alphabet.count])
        }
        return payload
    }

    /// Encrypts the DID payload for registration using AES-128-CCM(key=aKey, nonce=10..1B, aad="devID", tag=4B).
    public static func encryptRegistrationDID(didPayload: Data, aKey: Data) throws -> Data {
        do {
            let ccm = try AES128CCM(key: aKey, tagLength: micTagLength)
            return try ccm.encrypt(nonce: setupDIDNonce, plaintext: didPayload, aad: setupDIDAAD)
        } catch {
            throw MiBLECryptoError.cipherFailure(error.localizedDescription)
        }
    }

    // MARK: - Standard Auth Login (HKDF mible-login-info + HMAC-SHA256)

    /// Derive 64-byte session keys via HKDF-SHA256(ikm=token, salt=app_rand||dev_rand, info="mible-login-info").
    public static func deriveSessionKeys(token: Data, appRand: Data, devRand: Data) throws -> MiBLESessionKeys {
        guard appRand.count == 16, devRand.count == 16 else {
            throw MiBLECryptoError.invalidRandomLength(app: appRand.count, dev: devRand.count)
        }
        var salt = Data(capacity: 32)
        salt.append(appRand)
        salt.append(devRand)

        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: token),
            salt: salt,
            info: loginHKDFInfo,
            outputByteCount: 64
        )
        let okm = derived.withUnsafeBytes { Data($0) }
        return MiBLESessionKeys(
            devKey: Data(okm[0..<16]),
            appKey: Data(okm[16..<32]),
            devIV: Data(okm[32..<36]),
            appIV: Data(okm[36..<40]),
            extra: Data(okm[40..<64])
        )
    }

    /// Expected 32-byte HMAC-SHA256 sent by the charger (parcel type 0x0C).
    public static func computeDevConfirm(devKey: Data, devRand: Data, appRand: Data) -> Data {
        var msg = Data(capacity: devRand.count + appRand.count)
        msg.append(devRand)
        msg.append(appRand)
        let mac = HMAC<SHA256>.authenticationCode(for: msg, using: SymmetricKey(data: devKey))
        return Data(mac)
    }

    /// 32-byte HMAC-SHA256 sent by the iOS app to the charger (parcel type 0x0A).
    public static func computeAppConfirm(appKey: Data, appRand: Data, devRand: Data) -> Data {
        var msg = Data(capacity: appRand.count + devRand.count)
        msg.append(appRand)
        msg.append(devRand)
        let mac = HMAC<SHA256>.authenticationCode(for: msg, using: SymmetricKey(data: appKey))
        return Data(mac)
    }

    /// Constant-time verification of the charger's confirmation HMAC.
    public static func verifyDevConfirm(devKey: Data, devRand: Data, appRand: Data, devConfirm: Data) -> Bool {
        let expected = computeDevConfirm(devKey: devKey, devRand: devRand, appRand: appRand)
        guard expected.count == devConfirm.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<expected.count {
            diff |= expected[i] ^ devConfirm[devConfirm.startIndex + i]
        }
        return diff == 0
    }
}

/// Stateful AES-128-CCM session cipher for MiBLE Standard Auth sessions.
public final class MscCipher {
    public let keys: MiBLESessionKeys
    public private(set) var appCounter: UInt32
    private let appCCM: AES128CCM
    private let devCCM: AES128CCM

    public init(keys: MiBLESessionKeys, initialAppCounter: UInt32 = 0) throws {
        self.keys = keys
        self.appCounter = initialAppCounter
        self.appCCM = try AES128CCM(key: keys.appKey, tagLength: StandardAuthCrypto.micTagLength)
        self.devCCM = try AES128CCM(key: keys.devKey, tagLength: StandardAuthCrypto.micTagLength)
    }

    /// Encrypt outbound MIoT-BLE Spec frame for characteristic `001A`.
    /// Nonce (12B): `app_iv(4B) || 00 00 00 00(4B) || uint32_LE(counter)(4B)`
    /// Wire payload: `uint16_LE(counter & 0xFFFF)(2B) || ciphertext || tag(4B)`
    public func encryptToDevice(_ plaintext: Data) throws -> Data {
        let counter = appCounter
        appCounter = counter &+ 1

        var nonce = Data(capacity: 12)
        nonce.append(keys.appIV)
        nonce.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        var counterLE = counter.littleEndian
        withUnsafeBytes(of: &counterLE) { nonce.append(contentsOf: $0) }

        do {
            let ctWithTag = try appCCM.encrypt(nonce: nonce, plaintext: plaintext)
            var output = Data(capacity: 2 + ctWithTag.count)
            var counterLo = UInt16(counter & 0xFFFF).littleEndian
            withUnsafeBytes(of: &counterLo) { output.append(contentsOf: $0) }
            output.append(ctWithTag)
            return output
        } catch {
            throw MiBLECryptoError.cipherFailure(error.localizedDescription)
        }
    }

    /// Decrypt inbound MIoT-BLE Spec frame from characteristic `001A` or `001B`.
    /// Wire payload: `counter_lo2(2B LE) || ciphertext || tag(4B)`
    /// Nonce (12B): `dev_iv(4B) || 00 00 00 00(4B) || counter_lo2(2B) || 00 00(2B)`
    public func decryptFromDevice(_ payload: Data) throws -> Data {
        guard payload.count > 2 + StandardAuthCrypto.micTagLength else {
            throw MiBLECryptoError.payloadTooShort(payload.count)
        }
        let counterLo2 = payload.prefix(2)
        let ctWithTag = payload.dropFirst(2)

        var nonce = Data(capacity: 12)
        nonce.append(keys.devIV)
        nonce.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        nonce.append(counterLo2)
        nonce.append(contentsOf: [0x00, 0x00])

        do {
            return try devCCM.decrypt(nonce: nonce, ciphertextWithTag: Data(ctWithTag))
        } catch {
            throw MiBLECryptoError.cipherFailure(error.localizedDescription)
        }
    }
}

// MARK: - Hex Helpers

public extension Data {
    init?(hexString: String) {
        let len = hexString.count
        guard len % 2 == 0 else { return nil }
        var data = Data(capacity: len / 2)
        var idx = hexString.startIndex
        while idx < hexString.endIndex {
            let next = hexString.index(idx, offsetBy: 2)
            guard let byte = UInt8(hexString[idx..<next], radix: 16) else { return nil }
            data.append(byte)
            idx = next
        }
        self = data
    }

    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
