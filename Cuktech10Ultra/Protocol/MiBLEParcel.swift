import Foundation

/// Errors thrown during MiBLE parcel framing, ACK handshake, or reassembly.
public enum MiBLEParcelError: Error, LocalizedError {
    case packetTooShort(String)
    case invalidHeader(String)
    case ackTimeout(String)
    case receiveTimeout(String)
    case deviceBusy(String)
    case deviceTimeout(String)
    case deviceCanceled(String)
    case maxRetransmitsExceeded(String)
    case unexpectedAck(channel: String, hex: String)

    public var errorDescription: String? {
        switch self {
        case .packetTooShort(let hex): return "Gói phân mảnh BLE quá ngắn: \(hex)"
        case .invalidHeader(let hex): return "Tiêu đề phân mảnh BLE không hợp lệ: \(hex)"
        case .ackTimeout(let ch): return "[\(ch)] Hết thời gian chờ ACK từ củ sạc"
        case .receiveTimeout(let ch): return "[\(ch)] Hết thời gian chờ dữ liệu từ củ sạc"
        case .deviceBusy(let ch): return "[\(ch)] Củ sạc đang bận xử lý lệnh khác"
        case .deviceTimeout(let ch): return "[\(ch)] Củ sạc báo timeout khi nhận gói"
        case .deviceCanceled(let ch): return "[\(ch)] Củ sạc hủy giao dịch phân mảnh"
        case .maxRetransmitsExceeded(let ch): return "[\(ch)] Vượt quá số lần truyền lại tối đa"
        case .unexpectedAck(let ch, let hex): return "[\(ch)] Phản hồi ACK không mong đợi: \(hex)"
        }
    }
}

public struct ReceivedParcel: Equatable, Sendable {
    public let dataType: UInt8
    public let payload: Data

    public init(dataType: UInt8, payload: Data) {
        self.dataType = dataType
        self.payload = payload
    }
}

public enum MiBLEParcelCodec {
    /// 18 bytes payload + 2 bytes seq = 20 bytes (safe for BLE ATT MTU 23).
    public static let defaultDMTU = 18

    public static let ackSuccess = Data([0x00, 0x00, 0x01, 0x00])
    public static let ackReady = Data([0x00, 0x00, 0x01, 0x01])
    public static let ackBusy = Data([0x00, 0x00, 0x01, 0x02])
    public static let ackTimeout = Data([0x00, 0x00, 0x01, 0x03])
    public static let ackCancel = Data([0x00, 0x00, 0x01, 0x04])
    public static let ackRetransmitPrefix = Data([0x00, 0x00, 0x01, 0x05])

    public static let ackSingleSuccess = Data([0x00, 0x00, 0x03, 0x00])
    public static let ackSingleBusy = Data([0x00, 0x00, 0x03, 0x02])

    /// Multi-pack initiation header: `00 00 00 <data_type:1B> <total_frames:u16_LE>`.
    public static func encodeCmdStart(dataType: UInt8, totalFrames: UInt16) -> Data {
        var data = Data([0x00, 0x00, 0x00, dataType])
        var framesLE = totalFrames.littleEndian
        withUnsafeBytes(of: &framesLE) { data.append(contentsOf: $0) }
        return data
    }

    /// Single-pack frame: `00 00 02 <data_type:1B> <payload>`.
    public static func encodeSinglePack(dataType: UInt8, payload: Data) -> Data {
        var data = Data([0x00, 0x00, 0x02, dataType])
        data.append(payload)
        return data
    }

    /// Split payload into 1-based sequence-numbered frames: `<seq:u16_LE> <chunk>`.
    public static func splitFrames(payload: Data, dmtu: Int = defaultDMTU) -> [Data] {
        let payload = Data(payload)
        let step = max(1, dmtu)
        if payload.isEmpty {
            var seq = UInt16(1).littleEndian
            return [withUnsafeBytes(of: &seq) { Data($0) }]
        }
        var frames: [Data] = []
        var seq: UInt16 = 1
        var offset = 0
        while offset < payload.count {
            let end = min(offset + step, payload.count)
            var frame = Data(capacity: 2 + (end - offset))
            var seqLE = seq.littleEndian
            withUnsafeBytes(of: &seqLE) { frame.append(contentsOf: $0) }
            frame.append(payload[offset..<end])
            frames.append(frame)
            offset = end
            seq &+= 1
        }
        return frames
    }
}

/// Pure state machine for reassembling inbound MiBLE parcels (multi-pack and single-pack).
public final class ParcelAssembler {
    private var active = false
    private var dataType: UInt8 = 0
    private var expectedFrames: Int = 0
    private var chunks: [Int: Data] = [:]

    public init() {}

    public func reset() {
        active = false
        dataType = 0
        expectedFrames = 0
        chunks.removeAll()
    }

    /// Feed one incoming BLE notification packet.
    /// Returns `(ackToSend, completedParcel)`.
    public func feed(_ rawPacket: Data) throws -> (ack: Data?, parcel: ReceivedParcel?) {
        let packet = Data(rawPacket)
        guard packet.count >= 2 else {
            throw MiBLEParcelError.packetTooShort(packet.hexString)
        }
        let seq = Int(UInt16(packet[0]) | (UInt16(packet[1]) << 8))

        if seq == 0 {
            guard packet.count >= 4 else {
                throw MiBLEParcelError.invalidHeader(packet.hexString)
            }
            let cmd = packet[2]
            if cmd == 0x00 {
                // Multi-pack start: 00 00 00 <data_type:1B> <total_frames:u16_LE>
                guard packet.count >= 6 else {
                    throw MiBLEParcelError.invalidHeader(packet.hexString)
                }
                dataType = packet[3]
                expectedFrames = Int(UInt16(packet[4]) | (UInt16(packet[5]) << 8))
                chunks.removeAll()
                active = expectedFrames > 0
                if !active {
                    return (MiBLEParcelCodec.ackSuccess, ReceivedParcel(dataType: dataType, payload: Data()))
                }
                return (MiBLEParcelCodec.ackReady, nil)
            }

            if cmd == 0x02 {
                // Single-pack: 00 00 02 <data_type:1B> <payload>
                let dtype = packet[3]
                let payload = Data(packet.dropFirst(4))
                reset()
                return (MiBLEParcelCodec.ackSingleSuccess, ReceivedParcel(dataType: dtype, payload: payload))
            }

            // 0x01 / 0x03 are ACKs for our outbound writes
            return (nil, nil)
        }

        // Data frame (seq >= 1)
        guard active else {
            return (nil, nil)
        }

        chunks[seq] = Data(packet.dropFirst(2))
        if chunks.count >= expectedFrames {
            for idx in 1...expectedFrames {
                if chunks[idx] == nil {
                    var req = MiBLEParcelCodec.ackRetransmitPrefix
                    var missingLE = UInt16(idx).littleEndian
                    withUnsafeBytes(of: &missingLE) { req.append(contentsOf: $0) }
                    return (req, nil)
                }
            }
            var assembled = Data()
            for idx in 1...expectedFrames {
                if let part = chunks[idx] {
                    assembled.append(part)
                }
            }
            let parcel = ReceivedParcel(dataType: dataType, payload: assembled)
            reset()
            return (MiBLEParcelCodec.ackSuccess, parcel)
        }

        return (nil, nil)
    }
}

/// Async FIFO queue helper backed by an actor for race-free ACK / Parcel awaiting.
public actor AsyncWaitQueue<Element: Sendable> {
    private var buffer: [Element] = []
    private var waiters: [(id: UUID, continuation: CheckedContinuation<Element, Error>)] = []

    public init() {}

    public func enqueue(_ item: Element) {
        if !waiters.isEmpty {
            let waiter = waiters.removeFirst()
            waiter.continuation.resume(returning: item)
        } else {
            buffer.append(item)
        }
    }

    public func clear() {
        buffer.removeAll()
    }

    public func cancelAll(with error: Error) {
        let pending = waiters
        waiters.removeAll()
        for waiter in pending {
            waiter.continuation.resume(throwing: error)
        }
    }

    public func dequeue(timeout: TimeInterval, timeoutError: @escaping @Sendable () -> Error) async throws -> Element {
        let waiterID = UUID()
        return try await withTaskCancellationHandler {
            try await self.dequeueIsolated(waiterID: waiterID, timeout: timeout, timeoutError: timeoutError)
        } onCancel: {
            Task {
                await self.timeoutWaiter(id: waiterID, error: CancellationError())
            }
        }
    }

    private func dequeueIsolated(
        waiterID: UUID,
        timeout: TimeInterval,
        timeoutError: @escaping @Sendable () -> Error
    ) async throws -> Element {
        if !buffer.isEmpty {
            return buffer.removeFirst()
        }
        return try await withCheckedThrowingContinuation { continuation in
            if !buffer.isEmpty {
                let item = buffer.removeFirst()
                continuation.resume(returning: item)
                return
            }
            waiters.append((id: waiterID, continuation: continuation))
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(0.05, timeout) * 1_000_000_000))
                await self?.timeoutWaiter(id: waiterID, error: timeoutError())
            }
        }
    }

    private func timeoutWaiter(id: UUID, error: Error) {
        if let idx = waiters.firstIndex(where: { $0.id == id }) {
            let waiter = waiters.remove(at: idx)
            waiter.continuation.resume(throwing: error)
        }
    }
}

/// Non-reentrant async FIFO mutex (equivalent to Python's `asyncio.Lock`) so BLE multi-frame writes never interleave.
public actor AsyncMutex {
    private var locked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init() {}

    public func lock() async {
        if !locked {
            locked = true
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    public func unlock() {
        if !waiters.isEmpty {
            let next = waiters.removeFirst()
            next.resume()
        } else {
            locked = false
        }
    }
}

/// Async MiBLE parcel transceiver bound to a single GATT characteristic (`0019`, `001A`, or `001B`).
public actor ParcelChannel {
    public let name: String
    public let dmtu: Int
    public let ackTimeout: TimeInterval

    private let writeHandler: @Sendable (Data) async throws -> Void
    private let onParcel: (@Sendable (ReceivedParcel) async -> Void)?

    private let assembler = ParcelAssembler()
    private let ackQueue = AsyncWaitQueue<Data>()
    private let rxQueue = AsyncWaitQueue<ReceivedParcel>()
    private let txMutex = AsyncMutex()

    public init(
        name: String,
        dmtu: Int = MiBLEParcelCodec.defaultDMTU,
        ackTimeout: TimeInterval = 8.0,
        writeHandler: @escaping @Sendable (Data) async throws -> Void,
        onParcel: (@Sendable (ReceivedParcel) async -> Void)? = nil
    ) {
        self.name = name
        self.dmtu = dmtu
        self.ackTimeout = ackTimeout
        self.writeHandler = writeHandler
        self.onParcel = onParcel
    }

    public func reset() async {
        assembler.reset()
        await ackQueue.clear()
        await rxQueue.clear()
    }

    public func cancelAll() async {
        let err = CancellationError()
        await ackQueue.cancelAll(with: err)
        await rxQueue.cancelAll(with: err)
    }

    /// Dispatch a raw BLE notification packet from CoreBluetooth.
    public func handleNotification(_ rawData: Data) async {
        let data = Data(rawData)
        // Outbound write ACKs: 00 00 01 XX or 00 00 03 XX
        if data.count >= 4, data[0] == 0x00, data[1] == 0x00, (data[2] == 0x01 || data[2] == 0x03) {
            await ackQueue.enqueue(data)
            return
        }

        do {
            let (ackToSend, parcel) = try assembler.feed(data)
            if let ack = ackToSend {
                try? await writeHandler(ack)
            }
            if let completed = parcel {
                if let callback = onParcel {
                    await callback(completed)
                } else {
                    await rxQueue.enqueue(completed)
                }
            }
        } catch {
            // Malformed fragment ignored; reset assembler to avoid stuck state
            assembler.reset()
        }
    }

    /// Wait for the next inbound parcel (used during StandardAuth handshake on 0019).
    public func receive(timeout: TimeInterval = 10.0) async throws -> ReceivedParcel {
        let chName = name
        return try await rxQueue.dequeue(timeout: timeout) {
            MiBLEParcelError.receiveTimeout(chName)
        }
    }

    /// Transmit a parcel using MiBLE multi-pack (or single-pack when explicitly requested and small enough).
    public func send(dataType: UInt8, payload: Data, singlePack: Bool = false) async throws {
        await txMutex.lock()
        do {
            try await sendUnlocked(dataType: dataType, payload: payload, singlePack: singlePack)
            await txMutex.unlock()
        } catch {
            await txMutex.unlock()
            throw error
        }
    }

    private func sendUnlocked(dataType: UInt8, payload: Data, singlePack: Bool) async throws {
        await ackQueue.clear()
        let chName = name

        if singlePack && payload.count <= dmtu - 2 {
            let pkt = MiBLEParcelCodec.encodeSinglePack(dataType: dataType, payload: payload)
            try await writeHandler(pkt)
            let ack = try await ackQueue.dequeue(timeout: ackTimeout) {
                MiBLEParcelError.ackTimeout(chName)
            }
            if ack == MiBLEParcelCodec.ackSingleSuccess { return }
            if ack == MiBLEParcelCodec.ackSingleBusy { throw MiBLEParcelError.deviceBusy(chName) }
            throw MiBLEParcelError.unexpectedAck(channel: chName, hex: ack.hexString)
        }

        let frames = MiBLEParcelCodec.splitFrames(payload: payload, dmtu: dmtu)
        let startCmd = MiBLEParcelCodec.encodeCmdStart(dataType: dataType, totalFrames: UInt16(frames.count))
        try await writeHandler(startCmd)

        let readyAck = try await ackQueue.dequeue(timeout: ackTimeout) {
            MiBLEParcelError.ackTimeout(chName)
        }
        guard readyAck == MiBLEParcelCodec.ackReady else {
            throw MiBLEParcelError.unexpectedAck(channel: chName, hex: readyAck.hexString)
        }

        var startIdx = 0
        var retries = 0

        while true {
            for idx in startIdx..<frames.count {
                try await writeHandler(frames[idx])
                // Small 8ms pacing delay prevents Telink BLE RX overflow
                try await Task.sleep(nanoseconds: 8_000_000)
            }

            let doneAck = try await ackQueue.dequeue(timeout: ackTimeout) {
                MiBLEParcelError.ackTimeout(chName)
            }
            if doneAck == MiBLEParcelCodec.ackSuccess {
                return
            }
            if doneAck.count >= 6 && doneAck.prefix(4) == MiBLEParcelCodec.ackRetransmitPrefix {
                retries += 1
                if retries > 3 {
                    throw MiBLEParcelError.maxRetransmitsExceeded(chName)
                }
                let reqSeq = Int(UInt16(doneAck[4]) | (UInt16(doneAck[5]) << 8))
                startIdx = max(0, min(frames.count - 1, reqSeq - 1))
                continue
            }
            if doneAck == MiBLEParcelCodec.ackBusy { throw MiBLEParcelError.deviceBusy(chName) }
            if doneAck == MiBLEParcelCodec.ackTimeout { throw MiBLEParcelError.deviceTimeout(chName) }
            if doneAck == MiBLEParcelCodec.ackCancel { throw MiBLEParcelError.deviceCanceled(chName) }
            throw MiBLEParcelError.unexpectedAck(channel: chName, hex: doneAck.hexString)
        }
    }
}
