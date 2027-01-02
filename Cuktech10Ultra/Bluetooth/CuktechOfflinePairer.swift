import CryptoKit
import Foundation

/// Output returned after a successful offline MiBLE Standard Auth (ECDH P-256) registration.
public struct OfflinePairingResult: Equatable, Sendable {
    public let tokenHex: String
    public let bindKeyHex: String
    public let didString: String
    public let peripheralUUID: UUID?
    public let mac: String?
    public let firmwareRevision: String?
    public let logs: [String]
}

/// Live step notifications emitted during offline pairing so the UI can guide the user.
public enum OfflinePairingStep: Sendable {
    case connecting
    case queryingDeviceInfo
    case startingECDH
    case waitingButtonConfirm
    case derivingKeys
    case sendingEncryptedDID
    case verifyingRegistration
    case succeeded(OfflinePairingResult)
}

public enum OfflinePairingError: Error, LocalizedError {
    case rejectedByCharger(codeHex: String, logs: [String])
    case unexpectedDeviceResponse(detail: String, logs: [String])
    case protocolFailure(underlying: String, logs: [String])
    case cancelled(logs: [String])

    public var logs: [String] {
        switch self {
        case .rejectedByCharger(_, let logs),
             .unexpectedDeviceResponse(_, let logs),
             .protocolFailure(_, let logs),
             .cancelled(let logs):
            return logs
        }
    }

    public var errorDescription: String? {
        switch self {
        case .rejectedByCharger(let hex, _):
            return "Củ sạc từ chối ghép đôi (mã \(hex)). Nếu củ sạc đang liên kết với Mi Home, hãy nhấn giữ nút cảm ứng trên củ sạc 5 giây cho đến khi khởi động lại rồi thử lại."
        case .unexpectedDeviceResponse(let detail, _):
            return "Phản hồi ghép đôi không mong đợi từ củ sạc: \(detail)"
        case .protocolFailure(let underlying, _):
            return underlying
        case .cancelled:
            return "Đã hủy quá trình ghép đôi trực tiếp."
        }
    }
}

/// Performs 100% offline MiBLE Standard Auth Registration (auth_type=4: ECDH P-256 + HKDF "mible-setup-info" + AES-128-CCM DID)
/// directly over BLE service `0xFE95` (`0010` / `0019`) without logging into Xiaomi Cloud / Mi Home.
public actor CuktechOfflinePairer {
    private let transport: any BLETransport
    private let handshakeTimeout: TimeInterval
    private let pubKeyConfirmTimeout: TimeInterval
    private let verifyTimeout: TimeInterval

    private var authChannel: ParcelChannel?
    private var authCtrlQueue = AsyncWaitQueue<Data>()
    private var earlyRejectionHex: String?
    private var logs: [String] = []
    private var cancelled = false
    private var startTimestamp: Date = Date()
    private var onLogCallback: (@Sendable (String) async -> Void)?

    private var authDataStreamContinuation: AsyncStream<Data>.Continuation?
    private var authCtrlStreamContinuation: AsyncStream<Data>.Continuation?
    private var authDataConsumerTask: Task<Void, Never>?
    private var authCtrlConsumerTask: Task<Void, Never>?

    public init(
        transport: any BLETransport,
        handshakeTimeout: TimeInterval = 12.0,
        pubKeyConfirmTimeout: TimeInterval = 35.0,
        verifyTimeout: TimeInterval = 20.0
    ) {
        self.transport = transport
        self.handshakeTimeout = handshakeTimeout
        self.pubKeyConfirmTimeout = pubKeyConfirmTimeout
        self.verifyTimeout = verifyTimeout
    }

    public func cancel() async {
        cancelled = true
        await cleanupTransport()
    }

    public func pair(
        onStep: (@Sendable (OfflinePairingStep) async -> Void)? = nil,
        onLog: (@Sendable (String) async -> Void)? = nil
    ) async throws -> OfflinePairingResult {
        logs.removeAll()
        earlyRejectionHex = nil
        cancelled = false
        startTimestamp = Date()
        authCtrlQueue = AsyncWaitQueue<Data>()
        onLogCallback = onLog

        await onStep?(.connecting)
        await recordLog("Connecting BLE transport (0xFE95)...")

        do {
            try await transport.connect()
            try checkNotCancelled()

            let resolvedID = await transport.resolvedPeripheralID
            let resolvedMAC = await transport.resolvedMAC
            await recordLog("Connected peripheral=\(resolvedID?.uuidString ?? "n/a") mac=\(resolvedMAC ?? "n/a")")

            let transportRef = transport
            let authCh = ParcelChannel(name: "0019", ackTimeout: pubKeyConfirmTimeout) { [weak self] data in
                await self?.recordLog("TX 0019: \(data.hexString)")
                try await transportRef.writeCharacteristic(
                    uuid: CuktechConstants.charAuthData,
                    data: data,
                    withResponse: false
                )
            }
            self.authChannel = authCh

            // Strict FIFO streams ensure back-to-back BLE notifications are never reordered
            var dataContOpt: AsyncStream<Data>.Continuation?
            let dataStream = AsyncStream<Data> { dataContOpt = $0 }
            var ctrlContOpt: AsyncStream<Data>.Continuation?
            let ctrlStream = AsyncStream<Data> { ctrlContOpt = $0 }
            guard let dataCont = dataContOpt, let ctrlCont = ctrlContOpt else {
                throw OfflinePairingError.protocolFailure(underlying: "Không thể khởi tạo hàng đợi BLE", logs: logs)
            }
            self.authDataStreamContinuation = dataCont
            self.authCtrlStreamContinuation = ctrlCont

            self.authDataConsumerTask = Task { [weak self] in
                for await raw in dataStream {
                    await self?.recordLog("RX 0019: \(raw.hexString)")
                    await authCh.handleNotification(raw)
                }
            }
            self.authCtrlConsumerTask = Task { [weak self] in
                for await raw in ctrlStream {
                    await self?.recordLog("RX 0010: \(raw.hexString)")
                    await self?.handleAuthCtrlNotification(raw, onStep: onStep)
                }
            }

            // Subscribe to 0019 (Auth Data) and 0010 (Auth Control)
            try await transport.startNotify(uuid: CuktechConstants.charAuthData) { raw in
                dataCont.yield(raw)
            }
            try await transport.startNotify(uuid: CuktechConstants.charAuthCtrl) { raw in
                ctrlCont.yield(raw)
            }

            // Optional firmware revision read on 0004 for diagnostics
            var firmwareRev: String?
            if let fwRaw = try? await transport.readCharacteristic(uuid: CuktechConstants.charFirmware) {
                let fwStr = String(decoding: fwRaw, as: UTF8.self)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\0 \r\n"))
                if !fwStr.isEmpty {
                    firmwareRev = fwStr
                    await recordLog("Firmware (0004): \(fwStr)")
                }
            }

            // Step 1: CMD_GET_INFO (A2 00 00 00) -> 0010
            try checkNotCancelled()
            await onStep?(.queryingDeviceInfo)
            await recordLog("TX 0010 (CMD_GET_INFO): \(CuktechConstants.authCmdGetInfo.hexString)")
            try await transport.writeCharacteristic(
                uuid: CuktechConstants.charAuthCtrl,
                data: CuktechConstants.authCmdGetInfo,
                withResponse: false
            )

            let infoParcel: ReceivedParcel
            do {
                infoParcel = try await authCh.receive(timeout: handshakeTimeout)
            } catch {
                if let rej = earlyRejectionHex {
                    throw OfflinePairingError.rejectedByCharger(codeHex: rej, logs: logs)
                }
                throw error
            }
            await recordLog("Device Info parcel type=0x\(String(format: "%02x", infoParcel.dataType)) len=\(infoParcel.payload.count) hex=\(infoParcel.payload.hexString)")

            // Determine DID payload: reuse existing DID bytes (after 4-byte header) if present, else generate fresh offline DID
            let didPayload: Data
            if infoParcel.payload.count > 4 {
                let candidate = Data(infoParcel.payload.dropFirst(4))
                let hasPrintable = candidate.contains { $0 >= 0x20 && $0 <= 0x7E }
                if hasPrintable {
                    didPayload = candidate
                    let ascii = Self.extractASCII(candidate)
                    await recordLog("Reusing device DID from CMD_GET_INFO (\(candidate.count)B): \(ascii)")
                } else {
                    didPayload = try StandardAuthCrypto.generateOfflineDIDPayload()
                    await recordLog("Generated new offline DID (\(didPayload.count)B): \(Self.extractASCII(didPayload))")
                }
            } else {
                didPayload = try StandardAuthCrypto.generateOfflineDIDPayload()
                await recordLog("Device appears unbound; generated offline DID (\(didPayload.count)B): \(Self.extractASCII(didPayload))")
            }

            // Step 2: Generate ephemeral P-256 keypair and send CMD_REG_START (15 00 00 00)
            try checkNotCancelled()
            await onStep?(.startingECDH)
            let keyPair = StandardAuthCrypto.generateRegistrationKeyPair()
            let ownPubKey64 = Data(keyPair.publicKey.rawRepresentation)
            await recordLog("Generated local ECDH P-256 pubkey (\(ownPubKey64.count)B)")

            await recordLog("TX 0010 (CMD_REG_START): \(CuktechConstants.authCmdRegStart.hexString)")
            try await transport.writeCharacteristic(
                uuid: CuktechConstants.charAuthCtrl,
                data: CuktechConstants.authCmdRegStart,
                withResponse: false
            )

            // Yield briefly so any immediate 0010 rejection arrives before starting multi-frame TX
            try? await Task.sleep(nanoseconds: 50_000_000)
            if let rej = earlyRejectionHex {
                throw OfflinePairingError.rejectedByCharger(codeHex: rej, logs: logs)
            }

            // If charger pauses for physical confirmation before sending RCV_RDY, gently prompt the user after 2.5s
            let confirmHintTask = Task {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                guard !Task.isCancelled else { return }
                await onStep?(.waitingButtonConfirm)
            }

            let remotePubParcel: ReceivedParcel
            do {
                try await authCh.send(dataType: CuktechConstants.parcelTypeRegPubKey, payload: ownPubKey64)
                confirmHintTask.cancel()
                await recordLog("Sent local P-256 pubkey; awaiting charger P-256 pubkey...")
                remotePubParcel = try await authCh.receive(timeout: pubKeyConfirmTimeout)
            } catch {
                confirmHintTask.cancel()
                if let rej = earlyRejectionHex {
                    throw OfflinePairingError.rejectedByCharger(codeHex: rej, logs: logs)
                }
                throw error
            }

            await recordLog("Received parcel type=0x\(String(format: "%02x", remotePubParcel.dataType)) len=\(remotePubParcel.payload.count)")
            guard remotePubParcel.dataType == CuktechConstants.parcelTypeRegPubKey else {
                throw OfflinePairingError.unexpectedDeviceResponse(
                    detail: "Chờ khóa công khai (0x03) nhưng nhận parcel 0x\(String(format: "%02x", remotePubParcel.dataType))",
                    logs: logs
                )
            }

            // Step 3: ECDH shared secret -> HKDF-SHA256("mible-setup-info") -> 12B token, 16B bindKey, 16B aKey
            try checkNotCancelled()
            await onStep?(.derivingKeys)
            let sharedSecret = try StandardAuthCrypto.computeRegistrationSharedSecret(
                privateKey: keyPair,
                remotePublicKeyData: remotePubParcel.payload
            )
            let setupKeys = StandardAuthCrypto.deriveSetupKeys(sharedSecret: sharedSecret)
            await recordLog("Derived offline 12B BLE Token (prefix=\(setupKeys.tokenHex.prefix(6))... len=\(setupKeys.token.count)B)")

            // Step 4: AES-128-CCM encrypt DID with aKey, nonce 10..1B, AAD "devID" -> send on 0019 (type 0x00)
            try checkNotCancelled()
            await onStep?(.sendingEncryptedDID)
            let encryptedDID = try StandardAuthCrypto.encryptRegistrationDID(didPayload: didPayload, aKey: setupKeys.aKey)
            await recordLog("Encrypted DID (\(encryptedDID.count)B); sending over 0019 (type 0x00)...")
            do {
                try await authCh.send(dataType: CuktechConstants.parcelTypeRegDID, payload: encryptedDID)
            } catch {
                if let rej = earlyRejectionHex {
                    throw OfflinePairingError.rejectedByCharger(codeHex: rej, logs: logs)
                }
                throw error
            }

            // Step 5: CMD_REG_VERIFY (13 00 00 00) -> 0010, expect 11 00 00 00
            try checkNotCancelled()
            await onStep?(.verifyingRegistration)
            await recordLog("TX 0010 (CMD_REG_VERIFY): \(CuktechConstants.authCmdRegVerify.hexString)")
            try await transport.writeCharacteristic(
                uuid: CuktechConstants.charAuthCtrl,
                data: CuktechConstants.authCmdRegVerify,
                withResponse: false
            )

            // Wait for final registration result on 0010 (ignore intermediate 0x14 confirmation prompts)
            let verifyDeadline = Date().addingTimeInterval(verifyTimeout)
            while true {
                let remaining = max(0.5, verifyDeadline.timeIntervalSinceNow)
                let ctrlResp = try await authCtrlQueue.dequeue(timeout: remaining) {
                    MiBLEParcelError.receiveTimeout("0010")
                }
                guard let prefix = ctrlResp.first else { continue }
                if prefix == CuktechConstants.authRspRegConfirmPrefix {
                    await onStep?(.waitingButtonConfirm)
                    continue
                }
                if prefix == CuktechConstants.authRspRegOKPrefix {
                    await recordLog("Registration verified OK (\(ctrlResp.hexString))!")
                    let result = OfflinePairingResult(
                        tokenHex: setupKeys.tokenHex,
                        bindKeyHex: setupKeys.bindKeyHex,
                        didString: Self.extractASCII(didPayload),
                        peripheralUUID: resolvedID,
                        mac: resolvedMAC,
                        firmwareRevision: firmwareRev,
                        logs: logs
                    )
                    await cleanupTransport()
                    await onStep?(.succeeded(result))
                    return result
                }
                throw OfflinePairingError.rejectedByCharger(codeHex: ctrlResp.hexString, logs: logs)
            }
        } catch let pairErr as OfflinePairingError {
            await cleanupTransport()
            throw pairErr
        } catch is CancellationError {
            await cleanupTransport()
            throw OfflinePairingError.cancelled(logs: logs)
        } catch {
            await recordLog("ERROR: \(error.localizedDescription)")
            await cleanupTransport()
            if cancelled {
                throw OfflinePairingError.cancelled(logs: logs)
            }
            if let rej = earlyRejectionHex {
                throw OfflinePairingError.rejectedByCharger(codeHex: rej, logs: logs)
            }
            throw OfflinePairingError.protocolFailure(underlying: error.localizedDescription, logs: logs)
        }
    }

    private func recordLog(_ message: String) async {
        let elapsed = Date().timeIntervalSince(startTimestamp)
        let entry = String(format: "[+%05.2fs] %@", elapsed, message)
        logs.append(entry)
        await onLogCallback?(entry)
    }

    private func handleAuthCtrlNotification(
        _ raw: Data,
        onStep: (@Sendable (OfflinePairingStep) async -> Void)?
    ) async {
        await authCtrlQueue.enqueue(raw)
        if let prefix = raw.first {
            if prefix == CuktechConstants.authRspRegFailPrefix {
                earlyRejectionHex = raw.hexString
                await authChannel?.cancelAll()
            } else if prefix == CuktechConstants.authRspRegConfirmPrefix {
                await onStep?(.waitingButtonConfirm)
            }
        }
    }

    private func checkNotCancelled() throws {
        if cancelled || Task.isCancelled {
            throw CancellationError()
        }
    }

    private func cleanupTransport() async {
        authDataStreamContinuation?.finish()
        authCtrlStreamContinuation?.finish()
        authDataStreamContinuation = nil
        authCtrlStreamContinuation = nil
        authDataConsumerTask?.cancel()
        authCtrlConsumerTask?.cancel()
        authDataConsumerTask = nil
        authCtrlConsumerTask = nil
        await authChannel?.cancelAll()
        await authCtrlQueue.cancelAll(with: BLETransportError.disconnected)
        await transport.stopNotify(uuid: CuktechConstants.charAuthCtrl)
        await transport.stopNotify(uuid: CuktechConstants.charAuthData)
        await transport.disconnect()
    }

    private static func extractASCII(_ data: Data) -> String {
        let filtered = data.filter { $0 >= 0x20 && $0 <= 0x7E }
        return String(decoding: filtered, as: UTF8.self)
    }
}
