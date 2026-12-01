//
//  CRC32.swift
//  PadBridge
//
//  The CRC-32 a DualShock 4 ends its Bluetooth reports with: the common one
//  (zlib's, polynomial 0xEDB88320), run over one seed byte — the HIDP header
//  the report travels under, 0xA1 for input, 0xA2 output, 0xA3 feature —
//  and then the report.
//

private let crcTable: [UInt32] = (0..<256).map { index in
    var value = UInt32(index)
    for _ in 0..<8 {
        value = value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1
    }
    return value
}

/// CRC-32 of `bytes`.
public func crc32(_ bytes: some Sequence<UInt8>) -> UInt32 {
    var crc: UInt32 = 0xFFFF_FFFF
    for byte in bytes {
        crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
    }
    return ~crc
}

/// CRC-32 of the seed byte followed by `bytes`, the way a DualShock 4 signs
/// a report.
public func crc32(seed: UInt8, _ bytes: some Sequence<UInt8>) -> UInt32 {
    crc32(CollectionOfOne(seed) + Array(bytes))
}

extension Array where Element == UInt8 {

    /// Append `value` as four bytes, least significant first.
    mutating func appendLittleEndian(_ value: UInt32) {
        for shift in stride(from: 0, to: 32, by: 8) {
            append(UInt8(truncatingIfNeeded: value >> UInt32(shift)))
        }
    }

    /// The little-endian `UInt16` at `offset`.
    func littleEndianUInt16(at offset: Int) -> UInt16 {
        UInt16(self[offset]) | UInt16(self[offset + 1]) << 8
    }

    /// The little-endian `UInt32` at `offset`.
    func littleEndianUInt32(at offset: Int) -> UInt32 {
        (0..<4).reduce(UInt32(0)) { value, index in value | UInt32(self[offset + index]) << UInt32(8 * index) }
    }
}
