//
//  HIDReportDescriptor.swift
//  PadBridge
//

/// A HID report descriptor, read just far enough to know how long each of
/// its reports is.
public struct HIDReportDescriptor: Sendable {

    public let bytes: [UInt8]

    /// Data bytes of each report — without its ID byte — by type and ID.
    private let sizes: [UInt16: Int]

    public init(_ bytes: [UInt8]) {
        self.bytes = bytes
        var bits: [UInt16: Int] = [:]
        var reportSize = 0
        var reportCount = 0
        var reportID: UInt8 = 0
        var index = 0
        while index < bytes.count {
            let prefix = bytes[index]
            if prefix == 0xFE {
                // A long item: its data size is the next byte.
                guard index + 1 < bytes.count else { break }
                index += 3 + Int(bytes[index + 1])
                continue
            }
            let size = [0, 1, 2, 4][Int(prefix & 0x03)]
            var value = 0
            for offset in 0..<size where index + 1 + offset < bytes.count {
                value |= Int(bytes[index + 1 + offset]) << (8 * offset)
            }
            let type = (prefix >> 2) & 0x03
            let tag = prefix >> 4
            switch (type, tag) {
            case (1, 0x7): reportSize = value
            case (1, 0x9): reportCount = value
            case (1, 0x8): reportID = UInt8(truncatingIfNeeded: value)
            case (0, 0x8): bits[Self.key(.input, reportID), default: 0] += reportSize * reportCount
            case (0, 0x9): bits[Self.key(.output, reportID), default: 0] += reportSize * reportCount
            case (0, 0xB): bits[Self.key(.feature, reportID), default: 0] += reportSize * reportCount
            default: break
            }
            index += 1 + size
        }
        sizes = bits.mapValues { ($0 + 7) / 8 }
    }

    /// The data bytes of a report — without its ID byte — or `nil` when the
    /// descriptor has no such report.
    public func size(of type: HIDReportType, id: UInt8) -> Int? {
        sizes[Self.key(type, id)]
    }

    private static func key(_ type: HIDReportType, _ id: UInt8) -> UInt16 {
        UInt16(type.rawValue) << 8 | UInt16(id)
    }
}
