import Foundation

public enum SpecOpcode: UInt8, Sendable {
    case setProperties = 0x00
    case setPropertiesRsp = 0x01
    case getProperties = 0x02
    case getPropertiesRsp = 0x03
    case propertiesChanged = 0x04
    case action = 0x05
    case actionRsp = 0x06
    case eventOccurred = 0x07
    case protocolExchange = 0xF0
}

public enum SpecValueType: UInt8, Sendable {
    case bool = 0
    case uint8 = 1
    case int8 = 2
    case uint16 = 3
    case int16 = 4
    case uint32 = 5
    case int32 = 6
    case uint64 = 7
    case int64 = 8
    case float = 9
    case string = 10
    case raw = 15 // Reserved / null type skipped gracefully by length
}

public enum SpecValue: Equatable, Sendable {
    case bool(Bool)
    case uint8(UInt8)
    case int8(Int8)
    case uint16(UInt16)
    case int16(Int16)
    case uint32(UInt32)
    case int32(Int32)
    case uint64(UInt64)
    case int64(Int64)
    case float(Float)
    case string(String)
    case raw(Data)

    public var valueType: SpecValueType {
        switch self {
        case .bool: return .bool
        case .uint8: return .uint8
        case .int8: return .int8
        case .uint16: return .uint16
        case .int16: return .int16
        case .uint32: return .uint32
        case .int32: return .int32
        case .uint64: return .uint64
        case .int64: return .int64
        case .float: return .float
        case .string: return .string
        case .raw: return .raw
        }
    }

    public var uint64Value: UInt64? {
        switch self {
        case .bool(let v): return v ? 1 : 0
        case .uint8(let v): return UInt64(v)
        case .int8(let v): return UInt64(bitPattern: Int64(v))
        case .uint16(let v): return UInt64(v)
        case .int16(let v): return UInt64(bitPattern: Int64(v))
        case .uint32(let v): return UInt64(v)
        case .int32(let v): return UInt64(bitPattern: Int64(v))
        case .uint64(let v): return v
        case .int64(let v): return UInt64(bitPattern: v)
        default: return nil
        }
    }

    public var intValue: Int? {
        switch self {
        case .bool(let v): return v ? 1 : 0
        case .uint8(let v): return Int(v)
        case .int8(let v): return Int(v)
        case .uint16(let v): return Int(v)
        case .int16(let v): return Int(v)
        case .uint32(let v): return Int(v)
        case .int32(let v): return Int(v)
        case .uint64(let v): return Int(truncatingIfNeeded: v)
        case .int64(let v): return Int(truncatingIfNeeded: v)
        default: return nil
        }
    }

    public var boolValue: Bool? {
        switch self {
        case .bool(let v): return v
        case .uint8(let v): return v != 0
        case .int8(let v): return v != 0
        case .uint16(let v): return v != 0
        case .uint32(let v): return v != 0
        default: return nil
        }
    }

    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }
}

public enum SpecProtocolError: Error, LocalizedError {
    case frameTooShort(Int)
    case frameTooLong(Int)
    case truncatedFrame(declared: Int, actual: Int)
    case unknownOpcode(UInt8)
    case invalidPropertyCount(Int)
    case malformedBody(String)
    case valueLengthMismatch(type: SpecValueType, expected: Int, actual: Int)

    public var errorDescription: String? {
        switch self {
        case .frameTooShort(let n): return "Khung MIoT Spec quá ngắn (\(n) byte)"
        case .frameTooLong(let n): return "Khung MIoT Spec quá dài (\(n) byte)"
        case .truncatedFrame(let d, let a): return "Khung MIoT Spec bị cắt (khai báo \(d)B, thực tế \(a)B)"
        case .unknownOpcode(let op): return String(format: "Opcode MIoT Spec không xác định: 0x%02x", op)
        case .invalidPropertyCount(let n): return "Số lượng thuộc tính không hợp lệ: \(n)"
        case .malformedBody(let msg): return "Dữ liệu MIoT Spec sai cấu trúc: \(msg)"
        case .valueLengthMismatch(let t, let e, let a):
            return "Độ dài giá trị kiểu \(t) không khớp (cần \(e)B, nhận \(a)B)"
        }
    }
}

public struct PropertyReadReq: Equatable, Sendable {
    public let siid: UInt8
    public let piid: UInt16

    public init(siid: UInt8, piid: UInt16) {
        self.siid = siid
        self.piid = piid
    }
}

public struct PropertyWriteReq: Equatable, Sendable {
    public let siid: UInt8
    public let piid: UInt16
    public let value: SpecValue

    public init(siid: UInt8, piid: UInt16, value: SpecValue) {
        self.siid = siid
        self.piid = piid
        self.value = value
    }
}

public struct PropertyValue: Equatable, Sendable {
    public let siid: UInt8
    public let piid: UInt16
    public let code: Int16
    public let value: SpecValue?

    public init(siid: UInt8, piid: UInt16, code: Int16 = 0, value: SpecValue? = nil) {
        self.siid = siid
        self.piid = piid
        self.code = code
        self.value = value
    }
}

public struct ActionArg: Equatable, Sendable {
    public let piid: UInt16
    public let value: SpecValue

    public init(piid: UInt16, value: SpecValue) {
        self.piid = piid
        self.value = value
    }
}

public struct SpecFrame: Equatable, Sendable {
    public let version: UInt8
    public let tid: UInt16
    public let opcode: SpecOpcode
    public let properties: [PropertyValue]
    public let actionCode: Int16?
    public let actionOut: [ActionArg]
    public let eventSiid: UInt8?
    public let eventEiid: UInt8?
    public let eventArgs: [ActionArg]
    public let rawPayload: Data

    public init(
        version: UInt8,
        tid: UInt16,
        opcode: SpecOpcode,
        properties: [PropertyValue] = [],
        actionCode: Int16? = nil,
        actionOut: [ActionArg] = [],
        eventSiid: UInt8? = nil,
        eventEiid: UInt8? = nil,
        eventArgs: [ActionArg] = [],
        rawPayload: Data = Data()
    ) {
        self.version = version
        self.tid = tid
        self.opcode = opcode
        self.properties = properties
        self.actionCode = actionCode
        self.actionOut = actionOut
        self.eventSiid = eventSiid
        self.eventEiid = eventEiid
        self.eventArgs = eventArgs
        self.rawPayload = rawPayload
    }
}

/// MIoT-BLE Spec v2 binary frame encoder & decoder.
public enum MIoTSpecCodec {
    public static func encodeValue(_ value: SpecValue) -> Data {
        switch value {
        case .bool(let v):
            return Data([v ? 1 : 0])
        case .uint8(let v):
            return Data([v])
        case .int8(let v):
            return Data([UInt8(bitPattern: v)])
        case .uint16(let v):
            var le = v.littleEndian
            return withUnsafeBytes(of: &le) { Data($0) }
        case .int16(let v):
            var le = v.littleEndian
            return withUnsafeBytes(of: &le) { Data($0) }
        case .uint32(let v):
            var le = v.littleEndian
            return withUnsafeBytes(of: &le) { Data($0) }
        case .int32(let v):
            var le = v.littleEndian
            return withUnsafeBytes(of: &le) { Data($0) }
        case .uint64(let v):
            var le = v.littleEndian
            return withUnsafeBytes(of: &le) { Data($0) }
        case .int64(let v):
            var le = v.littleEndian
            return withUnsafeBytes(of: &le) { Data($0) }
        case .float(let v):
            var bits = v.bitPattern.littleEndian
            return withUnsafeBytes(of: &bits) { Data($0) }
        case .string(let s):
            return Data(s.utf8)
        case .raw(let d):
            return d
        }
    }

    public static func decodeValue(type: SpecValueType, raw: Data) throws -> SpecValue {
        func paddedUnsigned(_ expected: Int) throws -> Data {
            if raw.count == expected { return raw }
            if raw.count < expected {
                var buf = raw
                buf.append(Data(repeating: 0, count: expected - raw.count))
                return buf
            }
            throw SpecProtocolError.valueLengthMismatch(type: type, expected: expected, actual: raw.count)
        }

        switch type {
        case .bool:
            guard raw.count >= 1 else {
                throw SpecProtocolError.valueLengthMismatch(type: .bool, expected: 1, actual: 0)
            }
            return .bool(raw[raw.startIndex] != 0)
        case .uint8:
            let buf = try paddedUnsigned(1)
            return .uint8(buf[buf.startIndex])
        case .int8:
            guard raw.count == 1 else {
                throw SpecProtocolError.valueLengthMismatch(type: .int8, expected: 1, actual: raw.count)
            }
            return .int8(Int8(bitPattern: raw[raw.startIndex]))
        case .uint16:
            let buf = try paddedUnsigned(2)
            return .uint16(readUInt16LE(buf, at: 0))
        case .int16:
            guard raw.count == 2 else {
                throw SpecProtocolError.valueLengthMismatch(type: .int16, expected: 2, actual: raw.count)
            }
            return .int16(Int16(bitPattern: readUInt16LE(raw, at: 0)))
        case .uint32:
            let buf = try paddedUnsigned(4)
            return .uint32(readUInt32LE(buf, at: 0))
        case .int32:
            guard raw.count == 4 else {
                throw SpecProtocolError.valueLengthMismatch(type: .int32, expected: 4, actual: raw.count)
            }
            return .int32(Int32(bitPattern: readUInt32LE(raw, at: 0)))
        case .uint64:
            let buf = try paddedUnsigned(8)
            return .uint64(readUInt64LE(buf, at: 0))
        case .int64:
            guard raw.count == 8 else {
                throw SpecProtocolError.valueLengthMismatch(type: .int64, expected: 8, actual: raw.count)
            }
            return .int64(Int64(bitPattern: readUInt64LE(raw, at: 0)))
        case .float:
            guard raw.count == 4 else {
                throw SpecProtocolError.valueLengthMismatch(type: .float, expected: 4, actual: raw.count)
            }
            return .float(Float(bitPattern: readUInt32LE(raw, at: 0)))
        case .string:
            return .string(String(decoding: raw, as: UTF8.self))
        case .raw:
            return .raw(raw)
        }
    }

    public static func encodeProtocolExchange(tid: UInt16, version: UInt8 = 2) throws -> Data {
        try buildFrame(version: version, tid: tid, opcode: .protocolExchange, body: Data())
    }

    public static func encodeGetProperties(tid: UInt16, properties: [PropertyReadReq], version: UInt8 = 2) throws -> Data {
        guard (1...255).contains(properties.count) else {
            throw SpecProtocolError.invalidPropertyCount(properties.count)
        }
        var body = Data([UInt8(properties.count)])
        for prop in properties {
            body.append(prop.siid)
            appendUInt16LE(prop.piid, to: &body)
        }
        return try buildFrame(version: version, tid: tid, opcode: .getProperties, body: body)
    }

    public static func encodeSetProperties(tid: UInt16, properties: [PropertyWriteReq], version: UInt8 = 2) throws -> Data {
        guard (1...255).contains(properties.count) else {
            throw SpecProtocolError.invalidPropertyCount(properties.count)
        }
        var body = Data([UInt8(properties.count)])
        for prop in properties {
            let encoded = encodeValue(prop.value)
            guard encoded.count <= 0x0FFF else {
                throw SpecProtocolError.frameTooLong(encoded.count)
            }
            body.append(prop.siid)
            appendUInt16LE(prop.piid, to: &body)
            let typeLen = (UInt16(prop.value.valueType.rawValue & 0x0F) << 12) | UInt16(encoded.count & 0x0FFF)
            appendUInt16LE(typeLen, to: &body)
            body.append(encoded)
        }
        return try buildFrame(version: version, tid: tid, opcode: .setProperties, body: body)
    }

    public static func encodeAction(
        tid: UInt16,
        siid: UInt8,
        aiid: UInt8,
        args: [ActionArg] = [],
        version: UInt8 = 2
    ) throws -> Data {
        var body = Data([siid, aiid, UInt8(args.count)])
        for arg in args {
            let encoded = encodeValue(arg.value)
            guard encoded.count <= 0x0FFF else {
                throw SpecProtocolError.frameTooLong(encoded.count)
            }
            appendUInt16LE(arg.piid, to: &body)
            let typeLen = (UInt16(arg.value.valueType.rawValue & 0x0F) << 12) | UInt16(encoded.count & 0x0FFF)
            appendUInt16LE(typeLen, to: &body)
            body.append(encoded)
        }
        return try buildFrame(version: version, tid: tid, opcode: .action, body: body)
    }

    public static func decodeFrame(_ frame: Data) throws -> SpecFrame {
        guard frame.count >= 5 else {
            throw SpecProtocolError.frameTooShort(frame.count)
        }
        let header = readUInt16LE(frame, at: 0)
        let tid = readUInt16LE(frame, at: 2)
        let opcodeRaw = frame[frame.startIndex + 4]

        let version = UInt8((header >> 12) & 0x0F)
        let declaredLen = Int(header & 0x0FFF)
        guard declaredLen <= frame.count, declaredLen >= 5 else {
            throw SpecProtocolError.truncatedFrame(declared: declaredLen, actual: frame.count)
        }
        guard let opcode = SpecOpcode(rawValue: opcodeRaw) else {
            throw SpecProtocolError.unknownOpcode(opcodeRaw)
        }

        let body = Data(frame[(frame.startIndex + 5)..<(frame.startIndex + declaredLen)])

        switch opcode {
        case .protocolExchange:
            return SpecFrame(version: version, tid: tid, opcode: opcode, rawPayload: body)

        case .setPropertiesRsp:
            guard !body.isEmpty else { throw SpecProtocolError.malformedBody("Empty set_properties-rsp") }
            let count = Int(body[0])
            var offset = 1
            var props: [PropertyValue] = []
            for _ in 0..<count {
                guard offset + 5 <= body.count else {
                    throw SpecProtocolError.malformedBody("Truncated set_properties-rsp")
                }
                let siid = body[offset]
                let piid = readUInt16LE(body, at: offset + 1)
                let code = Int16(bitPattern: readUInt16LE(body, at: offset + 3))
                offset += 5
                props.append(PropertyValue(siid: siid, piid: piid, code: code))
            }
            return SpecFrame(version: version, tid: tid, opcode: opcode, properties: props, rawPayload: body)

        case .getPropertiesRsp:
            guard !body.isEmpty else { throw SpecProtocolError.malformedBody("Empty get_properties-rsp") }
            let count = Int(body[0])
            var offset = 1
            var props: [PropertyValue] = []
            for _ in 0..<count {
                guard offset + 5 <= body.count else {
                    throw SpecProtocolError.malformedBody("Truncated get_properties-rsp header")
                }
                let siid = body[offset]
                let piid = readUInt16LE(body, at: offset + 1)
                let code = Int16(bitPattern: readUInt16LE(body, at: offset + 3))
                offset += 5
                if code != 0 {
                    props.append(PropertyValue(siid: siid, piid: piid, code: code))
                    continue
                }
                guard offset + 2 <= body.count else {
                    throw SpecProtocolError.malformedBody("Truncated get_properties-rsp type_len")
                }
                let typeLen = readUInt16LE(body, at: offset)
                offset += 2
                let (vtype, vlen) = decodeTypeAndLen(typeLen)
                guard offset + vlen <= body.count else {
                    throw SpecProtocolError.malformedBody("Truncated get_properties-rsp value")
                }
                let valData = Data(body[offset..<(offset + vlen)])
                offset += vlen
                let decoded = try decodeValue(type: vtype, raw: valData)
                props.append(PropertyValue(siid: siid, piid: piid, code: 0, value: decoded))
            }
            return SpecFrame(version: version, tid: tid, opcode: opcode, properties: props, rawPayload: body)

        case .propertiesChanged:
            guard !body.isEmpty else { throw SpecProtocolError.malformedBody("Empty properties_changed") }
            let count = Int(body[0])
            var offset = 1
            var props: [PropertyValue] = []
            for _ in 0..<count {
                guard offset + 5 <= body.count else {
                    throw SpecProtocolError.malformedBody("Truncated properties_changed header")
                }
                let siid = body[offset]
                let piid = readUInt16LE(body, at: offset + 1)
                let typeLen = readUInt16LE(body, at: offset + 3)
                offset += 5
                let (vtype, vlen) = decodeTypeAndLen(typeLen)
                guard offset + vlen <= body.count else {
                    throw SpecProtocolError.malformedBody("Truncated properties_changed value")
                }
                let valData = Data(body[offset..<(offset + vlen)])
                offset += vlen
                let decoded = try decodeValue(type: vtype, raw: valData)
                props.append(PropertyValue(siid: siid, piid: piid, code: 0, value: decoded))
            }
            return SpecFrame(version: version, tid: tid, opcode: opcode, properties: props, rawPayload: body)

        case .actionRsp:
            guard body.count >= 2 else { throw SpecProtocolError.malformedBody("Truncated action-rsp") }
            let code = Int16(bitPattern: readUInt16LE(body, at: 0))
            var outArgs: [ActionArg] = []
            if code == 0 && body.count >= 3 {
                let count = Int(body[2])
                var offset = 3
                for _ in 0..<count {
                    guard offset + 4 <= body.count else {
                        throw SpecProtocolError.malformedBody("Truncated action-rsp arg")
                    }
                    let piid = readUInt16LE(body, at: offset)
                    let typeLen = readUInt16LE(body, at: offset + 2)
                    offset += 4
                    let (vtype, vlen) = decodeTypeAndLen(typeLen)
                    guard offset + vlen <= body.count else {
                        throw SpecProtocolError.malformedBody("Truncated action-rsp value")
                    }
                    let valData = Data(body[offset..<(offset + vlen)])
                    offset += vlen
                    let decoded = try decodeValue(type: vtype, raw: valData)
                    outArgs.append(ActionArg(piid: piid, value: decoded))
                }
            }
            return SpecFrame(version: version, tid: tid, opcode: opcode, actionCode: code, actionOut: outArgs, rawPayload: body)

        case .eventOccurred:
            guard body.count >= 3 else { throw SpecProtocolError.malformedBody("Truncated event_occured") }
            let siid = body[0]
            let eiid = body[1]
            let count = Int(body[2])
            var offset = 3
            var args: [ActionArg] = []
            for _ in 0..<count {
                guard offset + 4 <= body.count else {
                    throw SpecProtocolError.malformedBody("Truncated event arg")
                }
                let piid = readUInt16LE(body, at: offset)
                let typeLen = readUInt16LE(body, at: offset + 2)
                offset += 4
                let (vtype, vlen) = decodeTypeAndLen(typeLen)
                guard offset + vlen <= body.count else {
                    throw SpecProtocolError.malformedBody("Truncated event value")
                }
                let valData = Data(body[offset..<(offset + vlen)])
                offset += vlen
                let decoded = try decodeValue(type: vtype, raw: valData)
                args.append(ActionArg(piid: piid, value: decoded))
            }
            return SpecFrame(
                version: version,
                tid: tid,
                opcode: opcode,
                eventSiid: siid,
                eventEiid: eiid,
                eventArgs: args,
                rawPayload: body
            )

        default:
            return SpecFrame(version: version, tid: tid, opcode: opcode, rawPayload: body)
        }
    }

    // MARK: - Private Binary Helpers

    private static func buildFrame(version: UInt8, tid: UInt16, opcode: SpecOpcode, body: Data) throws -> Data {
        let totalLen = 5 + body.count
        guard totalLen <= 0x0FFF else {
            throw SpecProtocolError.frameTooLong(totalLen)
        }
        let header = (UInt16(version & 0x0F) << 12) | UInt16(totalLen & 0x0FFF)
        var out = Data(capacity: totalLen)
        appendUInt16LE(header, to: &out)
        appendUInt16LE(tid, to: &out)
        out.append(opcode.rawValue)
        out.append(body)
        return out
    }

    private static func decodeTypeAndLen(_ word: UInt16) -> (SpecValueType, Int) {
        let typeID = UInt8((word >> 12) & 0x0F)
        let length = Int(word & 0x0FFF)
        let vtype = SpecValueType(rawValue: typeID) ?? .raw
        return (vtype, length)
    }

    private static func appendUInt16LE(_ value: UInt16, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func readUInt16LE(_ data: Data, at offset: Int) -> UInt16 {
        let i = data.startIndex + offset
        return UInt16(data[i]) | (UInt16(data[i + 1]) << 8)
    }

    private static func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
        let i = data.startIndex + offset
        return UInt32(data[i])
            | (UInt32(data[i + 1]) << 8)
            | (UInt32(data[i + 2]) << 16)
            | (UInt32(data[i + 3]) << 24)
    }

    private static func readUInt64LE(_ data: Data, at offset: Int) -> UInt64 {
        let lo = UInt64(readUInt32LE(data, at: offset))
        let hi = UInt64(readUInt32LE(data, at: offset + 4))
        return lo | (hi << 32)
    }
}
