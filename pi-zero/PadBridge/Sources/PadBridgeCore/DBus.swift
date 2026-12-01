//
//  DBus.swift
//  PadBridge
//
//  D-Bus messages, encoded and decoded: what the bridge needs to talk to
//  bluetoothd — method calls and their replies, and the calls bluetoothd
//  makes back (its agent and profile objects) — without libdbus, so the
//  bridge stays one static binary. Little-endian only; the Pi is.
//

/// A D-Bus value with its type.
public indirect enum DBusValue: Equatable, Sendable {
    case byte(UInt8)
    case boolean(Bool)
    case int16(Int16)
    case uint16(UInt16)
    case int32(Int32)
    case uint32(UInt32)
    case int64(Int64)
    case uint64(UInt64)
    case double(Double)
    case string(String)
    case objectPath(String)
    case signature(String)
    case unixFD(UInt32)
    /// An array of values of the type `element` (a signature).
    case array(element: String, [DBusValue])
    case dictionaryEntry(DBusValue, DBusValue)
    case structure([DBusValue])
    case variant(DBusValue)

    /// A dictionary of string keys and variant values, `a{sv}`: how BlueZ
    /// takes options and gives properties.
    public static func properties(_ entries: [(String, DBusValue)]) -> DBusValue {
        .array(element: "{sv}", entries.map { .dictionaryEntry(.string($0.0), .variant($0.1)) })
    }

    public var signature: String {
        switch self {
        case .byte: "y"
        case .boolean: "b"
        case .int16: "n"
        case .uint16: "q"
        case .int32: "i"
        case .uint32: "u"
        case .int64: "x"
        case .uint64: "t"
        case .double: "d"
        case .string: "s"
        case .objectPath: "o"
        case .signature: "g"
        case .unixFD: "h"
        case .array(let element, _): "a" + element
        case .dictionaryEntry(let key, let value): "{" + key.signature + value.signature + "}"
        case .structure(let fields): "(" + fields.map(\.signature).joined() + ")"
        case .variant: "v"
        }
    }

    /// The value inside a variant, or the value itself.
    public var unwrapped: DBusValue {
        if case .variant(let inner) = self { return inner.unwrapped }
        return self
    }

    public var stringValue: String? {
        switch unwrapped {
        case .string(let value), .objectPath(let value), .signature(let value): value
        default: nil
        }
    }

    public var boolValue: Bool? {
        if case .boolean(let value) = unwrapped { return value }
        return nil
    }
}

public struct DBusError: Error, CustomStringConvertible, Sendable {
    public let description: String
    public init(_ description: String) { self.description = description }
}

/// One D-Bus message.
public struct DBusMessage: Equatable, Sendable {

    public enum Kind: UInt8, Sendable {
        case methodCall = 1
        case methodReturn = 2
        case error = 3
        case signal = 4
    }

    public var kind: Kind
    /// 0x01: no reply expected.
    public var flags: UInt8 = 0
    public var serial: UInt32 = 0
    public var path: String?
    public var interface: String?
    public var member: String?
    public var errorName: String?
    public var replySerial: UInt32?
    public var destination: String?
    public var sender: String?
    public var body: [DBusValue] = []

    public init(kind: Kind) {
        self.kind = kind
    }

    /// A method call to `member` of `interface` on `path` at `destination`.
    public static func methodCall(
        destination: String, path: String, interface: String, member: String, body: [DBusValue] = []
    ) -> DBusMessage {
        var message = DBusMessage(kind: .methodCall)
        message.destination = destination
        message.path = path
        message.interface = interface
        message.member = member
        message.body = body
        return message
    }

    /// The reply to this call.
    public func reply(_ body: [DBusValue] = []) -> DBusMessage {
        var message = DBusMessage(kind: .methodReturn)
        message.replySerial = serial
        message.destination = sender
        message.flags = 0x01
        message.body = body
        return message
    }

    /// The error reply to this call.
    public func errorReply(_ name: String, _ text: String) -> DBusMessage {
        var message = DBusMessage(kind: .error)
        message.replySerial = serial
        message.destination = sender
        message.errorName = name
        message.flags = 0x01
        message.body = [.string(text)]
        return message
    }

    public var bodySignature: String {
        body.map(\.signature).joined()
    }

    // MARK: - Encoding

    public func encoded() -> [UInt8] {
        var bodyWriter = DBusWriter()
        for value in body {
            bodyWriter.write(value)
        }

        var fields: [DBusValue] = []
        func field(_ code: UInt8, _ value: DBusValue?) {
            if let value { fields.append(.structure([.byte(code), .variant(value)])) }
        }
        field(1, path.map(DBusValue.objectPath))
        field(2, interface.map(DBusValue.string))
        field(3, member.map(DBusValue.string))
        field(4, errorName.map(DBusValue.string))
        field(5, replySerial.map(DBusValue.uint32))
        field(6, destination.map(DBusValue.string))
        field(7, sender.map(DBusValue.string))
        field(8, body.isEmpty ? nil : .signature(bodySignature))

        var writer = DBusWriter()
        writer.write(.byte(0x6C))  // 'l': little-endian
        writer.write(.byte(kind.rawValue))
        writer.write(.byte(flags))
        writer.write(.byte(1))
        writer.write(.uint32(UInt32(bodyWriter.bytes.count)))
        writer.write(.uint32(serial))
        writer.write(.array(element: "(yv)", fields))
        writer.align(8)
        return writer.bytes + bodyWriter.bytes
    }

    // MARK: - Decoding

    /// The length of the message at the start of `bytes`, once its fixed
    /// header is there; `nil` before.
    public static func length(of bytes: ArraySlice<UInt8>) throws -> Int? {
        guard bytes.count >= 16 else { return nil }
        let start = bytes.startIndex
        guard bytes[start] == 0x6C else { throw DBusError("big-endian message") }
        let header = Array(bytes[start..<(start + 16)])
        let bodyLength = Int(header.littleEndianUInt32(at: 4))
        let fieldsLength = Int(header.littleEndianUInt32(at: 12))
        let bodyStart = (16 + fieldsLength + 7) & ~7
        return bodyStart + bodyLength
    }

    /// Decode a whole message.
    public init(decoding bytes: [UInt8]) throws {
        guard let length = try Self.length(of: bytes[...]), bytes.count >= length else {
            throw DBusError("short message")
        }
        guard let kind = Kind(rawValue: bytes[1]) else { throw DBusError("unknown message type \(bytes[1])") }
        self.kind = kind
        flags = bytes[2]
        serial = bytes.littleEndianUInt32(at: 8)

        var reader = DBusReader(bytes: bytes, offset: 12)
        var signature = "a(yv)"[...]
        let fields = try reader.read(&signature)
        var bodySignature = ""
        if case .array(_, let entries) = fields {
            for case .structure(let pair) in entries {
                guard pair.count == 2, case .byte(let code) = pair[0] else { continue }
                let value = pair[1].unwrapped
                switch code {
                case 1: path = value.stringValue
                case 2: interface = value.stringValue
                case 3: member = value.stringValue
                case 4: errorName = value.stringValue
                case 5: if case .uint32(let number) = value { replySerial = number }
                case 6: destination = value.stringValue
                case 7: sender = value.stringValue
                case 8: bodySignature = value.stringValue ?? ""
                default: break
                }
            }
        }

        reader.align(8)
        var remaining = bodySignature[...]
        while !remaining.isEmpty {
            body.append(try reader.read(&remaining))
        }
    }
}

/// Writes values with D-Bus alignment, relative to the start of `bytes`.
struct DBusWriter {
    var bytes: [UInt8] = []

    mutating func align(_ boundary: Int) {
        while bytes.count % boundary != 0 { bytes.append(0) }
    }

    private mutating func little<T: FixedWidthInteger>(_ value: T) {
        align(MemoryLayout<T>.size)
        withUnsafeBytes(of: value.littleEndian) { bytes += $0 }
    }

    mutating func write(_ value: DBusValue) {
        switch value {
        case .byte(let v): bytes.append(v)
        case .boolean(let v): little(UInt32(v ? 1 : 0))
        case .int16(let v): little(v)
        case .uint16(let v): little(v)
        case .int32(let v): little(v)
        case .uint32(let v): little(v)
        case .int64(let v): little(v)
        case .uint64(let v): little(v)
        case .double(let v): little(v.bitPattern)
        case .unixFD(let v): little(v)
        case .string(let v), .objectPath(let v):
            let utf8 = Array(v.utf8)
            little(UInt32(utf8.count))
            bytes += utf8
            bytes.append(0)
        case .signature(let v):
            let utf8 = Array(v.utf8)
            bytes.append(UInt8(utf8.count))
            bytes += utf8
            bytes.append(0)
        case .array(let element, let values):
            align(4)
            let lengthOffset = bytes.count
            bytes += [0, 0, 0, 0]
            align(dbusAlignment(of: element))
            let start = bytes.count
            for item in values { write(item) }
            let length = UInt32(bytes.count - start)
            for index in 0..<4 {
                bytes[lengthOffset + index] = UInt8(truncatingIfNeeded: length >> UInt32(8 * index))
            }
        case .dictionaryEntry(let key, let entryValue):
            align(8)
            write(key)
            write(entryValue)
        case .structure(let fields):
            align(8)
            for field in fields { write(field) }
        case .variant(let inner):
            write(.signature(inner.signature))
            write(inner)
        }
    }
}

/// Reads values with D-Bus alignment, relative to the start of `bytes`.
struct DBusReader {
    let bytes: [UInt8]
    var offset: Int

    mutating func align(_ boundary: Int) {
        offset = (offset + boundary - 1) / boundary * boundary
    }

    private mutating func take(_ count: Int) throws -> ArraySlice<UInt8> {
        guard offset + count <= bytes.count else { throw DBusError("message ends early") }
        defer { offset += count }
        return bytes[offset..<(offset + count)]
    }

    private mutating func little<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        align(MemoryLayout<T>.size)
        let slice = try take(MemoryLayout<T>.size)
        return slice.reversed().reduce(T.zero) { ($0 << 8) | T(truncatingIfNeeded: $1) }
    }

    private mutating func string(lengthBytes: Int) throws -> String {
        let length = lengthBytes == 1 ? Int(try take(1).first!) : Int(try little(UInt32.self))
        let utf8 = try take(length)
        _ = try take(1)  // NUL
        return String(decoding: utf8, as: UTF8.self)
    }

    /// Read one value of the first complete type in `signature`, which loses
    /// that type.
    mutating func read(_ signature: inout Substring) throws -> DBusValue {
        guard let code = signature.first else { throw DBusError("empty signature") }
        signature.removeFirst()
        switch code {
        case "y": return .byte(try take(1).first!)
        case "b": return .boolean(try little(UInt32.self) != 0)
        case "n": return .int16(try little(Int16.self))
        case "q": return .uint16(try little(UInt16.self))
        case "i": return .int32(try little(Int32.self))
        case "u": return .uint32(try little(UInt32.self))
        case "x": return .int64(try little(Int64.self))
        case "t": return .uint64(try little(UInt64.self))
        case "d": return .double(Double(bitPattern: try little(UInt64.self)))
        case "h": return .unixFD(try little(UInt32.self))
        case "s": return .string(try string(lengthBytes: 4))
        case "o": return .objectPath(try string(lengthBytes: 4))
        case "g": return .signature(try string(lengthBytes: 1))
        case "v":
            var inner = try string(lengthBytes: 1)[...]
            return .variant(try read(&inner))
        case "a":
            let element = try dbusCompleteType(at: signature)
            signature = signature.dropFirst(element.count)
            let length = Int(try little(UInt32.self))
            align(dbusAlignment(of: String(element)))
            let end = offset + length
            var values: [DBusValue] = []
            while offset < end {
                var elementSignature = element
                values.append(try read(&elementSignature))
            }
            return .array(element: String(element), values)
        case "(":
            align(8)
            var fields: [DBusValue] = []
            while let next = signature.first, next != ")" {
                fields.append(try read(&signature))
            }
            guard !signature.isEmpty else { throw DBusError("unclosed struct") }
            signature.removeFirst()
            return .structure(fields)
        case "{":
            align(8)
            let key = try read(&signature)
            let value = try read(&signature)
            guard signature.first == "}" else { throw DBusError("unclosed dictionary entry") }
            signature.removeFirst()
            return .dictionaryEntry(key, value)
        default:
            throw DBusError("unknown type \(code)")
        }
    }
}

/// The first complete type in `signature`: `a{sv}` from `a{sv}s`.
func dbusCompleteType(at signature: Substring) throws -> Substring {
    guard let first = signature.first else { throw DBusError("missing type") }
    switch first {
    case "a":
        let element = try dbusCompleteType(at: signature.dropFirst())
        return signature.prefix(1 + element.count)
    case "(", "{":
        let close: Character = first == "(" ? ")" : "}"
        var depth = 0
        for (offset, character) in signature.enumerated() {
            if character == first { depth += 1 }
            if character == close {
                depth -= 1
                if depth == 0 { return signature.prefix(offset + 1) }
            }
        }
        throw DBusError("unclosed \(first)")
    default:
        return signature.prefix(1)
    }
}

/// The alignment of a value of the type `signature` starts with.
func dbusAlignment(of signature: String) -> Int {
    switch signature.first {
    case "y", "g", "v": 1
    case "n", "q": 2
    case "x", "t", "d", "(", "{": 8
    default: 4
    }
}

/// The SASL line that logs a client in as the user `uid`: EXTERNAL, the
/// user ID's decimal digits in hex.
public func dbusExternalAuthLine(uid: UInt32) -> String {
    "AUTH EXTERNAL " + hexString(String(uid).utf8).lowercased() + "\r\n"
}
