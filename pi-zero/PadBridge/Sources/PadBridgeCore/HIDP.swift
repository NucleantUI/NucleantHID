//
//  HIDP.swift
//  PadBridge
//
//  HIDP: HID over Bluetooth Classic. A device has two L2CAP channels, control
//  and interrupt; every message starts with one byte, the transaction type
//  in its high nibble and a parameter in the low one.
//

/// The L2CAP channel a HID device answers requests on.
public let hidControlPSM: UInt16 = 0x11
/// The L2CAP channel a HID device's reports stream on.
public let hidInterruptPSM: UInt16 = 0x13

/// Which kind of report a message is about.
public enum HIDReportType: UInt8, Sendable {
    case other = 0
    case input = 1
    case output = 2
    case feature = 3
}

/// The answer a device gives with a HANDSHAKE.
public enum HIDPResult: UInt8, Sendable {
    case successful = 0x0
    case notReady = 0x1
    case invalidReportID = 0x2
    case unsupportedRequest = 0x3
    case invalidParameter = 0x4
    case unknown = 0xE
    case fatal = 0xF
}

/// A HID_CONTROL operation.
public enum HIDControlOperation: UInt8, Sendable {
    case suspend = 0x3
    case exitSuspend = 0x4
    /// The host forgot the device: it is unpaired and the channels close.
    case virtualCableUnplug = 0x5
}

/// One HIDP message.
public enum HIDPMessage: Equatable, Sendable {
    case handshake(HIDPResult)
    case control(UInt8)
    /// Asks for a report; `size` is the most the host takes back.
    case getReport(HIDReportType, id: UInt8?, size: UInt16?)
    /// Sets a report: `report` starts with its ID.
    case setReport(HIDReportType, report: [UInt8])
    case getProtocol
    case setProtocol(UInt8)
    /// A report, starting with its ID: on the interrupt channel from either
    /// side, or on the control channel answering GET_REPORT.
    case data(HIDReportType, report: [UInt8])

    /// Read a message. Reports of every device here start with their ID.
    public init?(_ bytes: [UInt8]) {
        guard let header = bytes.first else { return nil }
        let parameter = header & 0x0F
        let type = HIDReportType(rawValue: parameter & 0x03) ?? .other
        let rest = Array(bytes.dropFirst())
        switch header & 0xF0 {
        case 0x00:
            self = .handshake(HIDPResult(rawValue: parameter) ?? .unknown)
        case 0x10:
            self = .control(parameter)
        case 0x40:
            let id = rest.first
            var size: UInt16?
            if parameter & 0x08 != 0, rest.count >= 3 {
                size = rest.littleEndianUInt16(at: 1)
            }
            self = .getReport(type, id: id, size: size)
        case 0x50:
            self = .setReport(type, report: rest)
        case 0x60:
            self = .getProtocol
        case 0x70:
            self = .setProtocol(parameter & 0x01)
        case 0xA0:
            self = .data(type, report: rest)
        default:
            return nil
        }
    }

    /// The message as sent.
    public var bytes: [UInt8] {
        switch self {
        case .handshake(let result):
            return [result.rawValue]
        case .control(let operation):
            return [0x10 | (operation & 0x0F)]
        case .getReport(let type, let id, let size):
            var bytes: [UInt8] = [0x40 | type.rawValue | (size == nil ? 0 : 0x08)]
            if let id { bytes.append(id) }
            if let size { bytes += [UInt8(size & 0xFF), UInt8(size >> 8)] }
            return bytes
        case .setReport(let type, let report):
            return [0x50 | type.rawValue] + report
        case .getProtocol:
            return [0x60]
        case .setProtocol(let mode):
            return [0x70 | (mode & 0x01)]
        case .data(let type, let report):
            return [0xA0 | type.rawValue] + report
        }
    }
}
