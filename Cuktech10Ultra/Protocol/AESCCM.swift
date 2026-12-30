import CommonCrypto
import Foundation

/// Errors thrown by RFC 3610 AES-128-CCM encryption / decryption.
public enum AESCCMError: Error, LocalizedError, Equatable {
    case invalidKeyLength(Int)
    case invalidNonceLength(Int)
    case invalidTagLength(Int)
    case payloadTooShort
    case aesBlockFailed(CCCryptorStatus)
    case authenticationFailed

    public var errorDescription: String? {
        switch self {
        case .invalidKeyLength(let n): return "AES-128-CCM requires a 16-byte key (got \(n))"
        case .invalidNonceLength(let n): return "AES-CCM nonce must be 7..13 bytes (got \(n))"
        case .invalidTagLength(let n): return "AES-CCM tag length must be even in 4..16 (got \(n))"
        case .payloadTooShort: return "AES-CCM ciphertext shorter than authentication tag"
        case .aesBlockFailed(let status): return "CommonCrypto AES-ECB failed with status \(status)"
        case .authenticationFailed: return "AES-128-CCM authentication tag mismatch"
        }
    }
}

/// RFC 3610 AES-128-CCM implementation backed by Apple's hardware-accelerated CommonCrypto AES-128-ECB.
/// MiBLE Standard Auth uses 16-byte AES-128 key, 12-byte nonce, 4-byte MIC tag, and empty AAD.
public struct AES128CCM {
    private let key: Data
    private let tagLength: Int

    public init(key: Data, tagLength: Int = 4) throws {
        guard key.count == kCCKeySizeAES128 else {
            throw AESCCMError.invalidKeyLength(key.count)
        }
        guard tagLength >= 4 && tagLength <= 16 && tagLength % 2 == 0 else {
            throw AESCCMError.invalidTagLength(tagLength)
        }
        self.key = key
        self.tagLength = tagLength
    }

    /// Encrypts plaintext with AES-128-CCM and returns `ciphertext || tag`.
    public func encrypt(nonce: Data, plaintext: Data, aad: Data = Data()) throws -> Data {
        let nonce = Data(nonce)
        let plaintext = Data(plaintext)
        let aad = Data(aad)
        guard (7...13).contains(nonce.count) else {
            throw AESCCMError.invalidNonceLength(nonce.count)
        }
        let lengthFieldSize = 15 - nonce.count

        // Step 1: Compute CBC-MAC tag T
        let tag = try computeCBCMAC(nonce: nonce, plaintext: plaintext, aad: aad, lengthFieldSize: lengthFieldSize)

        // Step 2: CTR encrypt authentication tag with A_0
        let a0 = makeCounterBlock(nonce: nonce, counter: 0, lengthFieldSize: lengthFieldSize)
        let s0 = try aesECBEncryptBlock(a0)
        var encryptedTag = Data(count: tagLength)
        for i in 0..<tagLength {
            encryptedTag[i] = tag[i] ^ s0[i]
        }

        // Step 3: CTR encrypt plaintext blocks starting at counter = 1
        var ciphertext = Data(capacity: plaintext.count + tagLength)
        var offset = 0
        var counter: UInt64 = 1
        while offset < plaintext.count {
            let chunkEnd = min(offset + 16, plaintext.count)
            let aj = makeCounterBlock(nonce: nonce, counter: counter, lengthFieldSize: lengthFieldSize)
            let sj = try aesECBEncryptBlock(aj)
            for i in 0..<(chunkEnd - offset) {
                ciphertext.append(plaintext[offset + i] ^ sj[i])
            }
            offset = chunkEnd
            counter += 1
        }

        ciphertext.append(encryptedTag)
        return ciphertext
    }

    /// Decrypts `ciphertext || tag` with AES-128-CCM and verifies the MIC tag in constant time.
    public func decrypt(nonce: Data, ciphertextWithTag: Data, aad: Data = Data()) throws -> Data {
        let nonce = Data(nonce)
        let ciphertextWithTag = Data(ciphertextWithTag)
        let aad = Data(aad)
        guard (7...13).contains(nonce.count) else {
            throw AESCCMError.invalidNonceLength(nonce.count)
        }
        guard ciphertextWithTag.count >= tagLength else {
            throw AESCCMError.payloadTooShort
        }
        let lengthFieldSize = 15 - nonce.count
        let ctLength = ciphertextWithTag.count - tagLength
        let ciphertext = ciphertextWithTag.prefix(ctLength)
        let encryptedTag = ciphertextWithTag.suffix(tagLength)

        // Step 1: Recover expected CBC-MAC tag T using A_0
        let a0 = makeCounterBlock(nonce: nonce, counter: 0, lengthFieldSize: lengthFieldSize)
        let s0 = try aesECBEncryptBlock(a0)
        var expectedTag = Data(count: tagLength)
        for i in 0..<tagLength {
            expectedTag[i] = encryptedTag[encryptedTag.startIndex + i] ^ s0[i]
        }

        // Step 2: CTR decrypt ciphertext blocks starting at counter = 1
        var plaintext = Data(capacity: ctLength)
        var offset = 0
        var counter: UInt64 = 1
        while offset < ctLength {
            let chunkEnd = min(offset + 16, ctLength)
            let aj = makeCounterBlock(nonce: nonce, counter: counter, lengthFieldSize: lengthFieldSize)
            let sj = try aesECBEncryptBlock(aj)
            for i in 0..<(chunkEnd - offset) {
                plaintext.append(ciphertext[ciphertext.startIndex + offset + i] ^ sj[i])
            }
            offset = chunkEnd
            counter += 1
        }

        // Step 3: Recompute CBC-MAC over recovered plaintext and compare in constant time
        let computedTag = try computeCBCMAC(nonce: nonce, plaintext: plaintext, aad: aad, lengthFieldSize: lengthFieldSize)
        guard constantTimeEqual(expectedTag, computedTag) else {
            throw AESCCMError.authenticationFailed
        }
        return plaintext
    }

    // MARK: - Internal RFC 3610 helpers

    private func computeCBCMAC(nonce: Data, plaintext: Data, aad: Data, lengthFieldSize: Int) throws -> Data {
        let hasAAD: UInt8 = aad.isEmpty ? 0 : 1
        let mPrime = UInt8((tagLength - 2) / 2)
        let lPrime = UInt8(lengthFieldSize - 1)
        let flagsB0: UInt8 = (hasAAD << 6) | (mPrime << 3) | lPrime

        var b0 = Data(capacity: 16)
        b0.append(flagsB0)
        b0.append(nonce)
        appendBigEndian(UInt64(plaintext.count), byteCount: lengthFieldSize, to: &b0)

        var x = try aesECBEncryptBlock(b0)

        if !aad.isEmpty {
            var aadBuffer = Data()
            if aad.count < 0xFF00 {
                appendBigEndian(UInt64(aad.count), byteCount: 2, to: &aadBuffer)
            } else {
                aadBuffer.append(contentsOf: [0xFF, 0xFE])
                appendBigEndian(UInt64(aad.count), byteCount: 4, to: &aadBuffer)
            }
            aadBuffer.append(aad)
            let pad = (16 - (aadBuffer.count % 16)) % 16
            if pad > 0 {
                aadBuffer.append(Data(repeating: 0, count: pad))
            }
            var offset = 0
            while offset < aadBuffer.count {
                var block = Data(count: 16)
                for i in 0..<16 {
                    block[i] = x[i] ^ aadBuffer[offset + i]
                }
                x = try aesECBEncryptBlock(block)
                offset += 16
            }
        }

        if !plaintext.isEmpty {
            var offset = 0
            while offset < plaintext.count {
                var block = Data(count: 16)
                let chunkLen = min(16, plaintext.count - offset)
                for i in 0..<16 {
                    let ptByte: UInt8 = i < chunkLen ? plaintext[offset + i] : 0
                    block[i] = x[i] ^ ptByte
                }
                x = try aesECBEncryptBlock(block)
                offset += 16
            }
        }

        return Data(x.prefix(tagLength))
    }

    private func makeCounterBlock(nonce: Data, counter: UInt64, lengthFieldSize: Int) -> Data {
        var block = Data(capacity: 16)
        block.append(UInt8(lengthFieldSize - 1))
        block.append(nonce)
        appendBigEndian(counter, byteCount: lengthFieldSize, to: &block)
        return block
    }

    private func appendBigEndian(_ value: UInt64, byteCount: Int, to data: inout Data) {
        for shift in stride(from: (byteCount - 1) * 8, through: 0, by: -8) {
            data.append(UInt8((value >> shift) & 0xFF))
        }
    }

    private func aesECBEncryptBlock(_ block: Data) throws -> Data {
        var outBytes = Data(count: kCCBlockSizeAES128)
        var numBytesEncrypted: size_t = 0
        let status: CCCryptorStatus = key.withUnsafeBytes { keyPtr in
            block.withUnsafeBytes { inPtr in
                outBytes.withUnsafeMutableBytes { outPtr in
                    CCCrypt(
                        CCOperation(kCCEncrypt),
                        CCAlgorithm(kCCAlgorithmAES128),
                        CCOptions(kCCOptionECBMode),
                        keyPtr.baseAddress,
                        kCCKeySizeAES128,
                        nil,
                        inPtr.baseAddress,
                        kCCBlockSizeAES128,
                        outPtr.baseAddress,
                        kCCBlockSizeAES128,
                        &numBytesEncrypted
                    )
                }
            }
        }
        guard status == kCCSuccess, numBytesEncrypted == kCCBlockSizeAES128 else {
            throw AESCCMError.aesBlockFailed(status)
        }
        return outBytes
    }

    private func constantTimeEqual(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<lhs.count {
            diff |= lhs[lhs.startIndex + i] ^ rhs[rhs.startIndex + i]
        }
        return diff == 0
    }
}
