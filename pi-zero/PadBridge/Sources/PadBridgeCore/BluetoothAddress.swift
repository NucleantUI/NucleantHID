//
//  BluetoothAddress.swift
//  PadBridge
//

/// A Bluetooth device address, its six bytes in the order it is written:
/// `"AA:BB:CC:DD:EE:FF"` is `[0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF]`.
public struct BluetoothAddress: Hashable, Sendable, CustomStringConvertible {

    public let bytes: [UInt8]

    public init?(bytes: some Collection<UInt8>) {
        guard bytes.count == 6 else { return nil }
        self.bytes = Array(bytes)
    }

    /// From its written form, `"AA:BB:CC:DD:EE:FF"`; either case.
    public init?(_ text: some StringProtocol) {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 6 else { return nil }
        var bytes: [UInt8] = []
        for part in parts {
            guard part.count == 2, let byte = UInt8(part, radix: 16) else { return nil }
            bytes.append(byte)
        }
        self.bytes = bytes
    }

    public var description: String {
        bytes.map(hexByte).joined(separator: ":")
    }

    /// The device's object under an adapter in BlueZ's D-Bus tree:
    /// `dev_AA_BB_CC_DD_EE_FF`.
    public var bluezNode: String {
        "dev_" + bytes.map(hexByte).joined(separator: "_")
    }
}

/// Two uppercase hex digits.
func hexByte(_ byte: UInt8) -> String {
    let digits: [Character] = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "A", "B", "C", "D", "E", "F"]
    return String([digits[Int(byte >> 4)], digits[Int(byte & 0x0F)]])
}

/// Every byte as two uppercase hex digits, nothing between.
func hexString(_ bytes: some Sequence<UInt8>) -> String {
    bytes.map(hexByte).joined()
}
