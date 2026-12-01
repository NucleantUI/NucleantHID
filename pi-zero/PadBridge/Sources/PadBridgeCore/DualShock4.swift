//
//  DualShock4.swift
//  PadBridge
//
//  The controller the phone sees: a DualShock 4 (CUH-ZCT2) on Bluetooth.
//  Its report descriptor and the feature reports it answers with are a real
//  controller's, so a host's DualShock 4 driver — iOS's, macOS's, Linux's
//  hid-playstation — takes it for one.
//

/// The reports of an emulated DualShock 4.
///
/// On Bluetooth a DualShock 4 first sends the short report 0x01 — sticks,
/// buttons, triggers — and switches to the full report 0x11, with motion,
/// touchpad, battery and a CRC, once the host reads its calibration or sends
/// it an output report: that is how a host says it knows the controller.
public final class DualShock4 {

    /// Sony.
    public static let vendorID: UInt16 = 0x054C
    /// DualShock 4, second model.
    public static let productID: UInt16 = 0x09CC
    public static let version: UInt16 = 0x0100
    /// What a DualShock 4 calls itself on Bluetooth.
    public static let name = "Wireless Controller"

    /// The controller's report descriptor as its SDP record gives it.
    public static let reportDescriptor: [UInt8] = [
        0x05, 0x01,  // Usage Page (Generic Desktop)
        0x09, 0x05,  // Usage (Game Pad)
        0xA1, 0x01,  // Collection (Application)
        0x85, 0x01,  // .Report ID (1)
        0x09, 0x30,  // .Usage (X)
        0x09, 0x31,  // .Usage (Y)
        0x09, 0x32,  // .Usage (Z)
        0x09, 0x35,  // .Usage (Rz)
        0x15, 0x00,  // .Logical Minimum (0)
        0x26, 0xFF, 0x00,  // .Logical Maximum (255)
        0x75, 0x08,  // .Report Size (8)
        0x95, 0x04,  // .Report Count (4)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x39,  // .Usage (Hat switch)
        0x15, 0x00,  // .Logical Minimum (0)
        0x25, 0x07,  // .Logical Maximum (7)
        0x75, 0x04,  // .Report Size (4)
        0x95, 0x01,  // .Report Count (1)
        0x81, 0x42,  // .Input (Data,Var,Abs,Null)
        0x05, 0x09,  // .Usage Page (Button)
        0x19, 0x01,  // .Usage Minimum (1)
        0x29, 0x0E,  // .Usage Maximum (14)
        0x15, 0x00,  // .Logical Minimum (0)
        0x25, 0x01,  // .Logical Maximum (1)
        0x75, 0x01,  // .Report Size (1)
        0x95, 0x0E,  // .Report Count (14)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x75, 0x06,  // .Report Size (6)
        0x95, 0x01,  // .Report Count (1)
        0x81, 0x01,  // .Input (Cnst,Arr,Abs)
        0x05, 0x01,  // .Usage Page (Generic Desktop)
        0x09, 0x33,  // .Usage (Rx)
        0x09, 0x34,  // .Usage (Ry)
        0x15, 0x00,  // .Logical Minimum (0)
        0x26, 0xFF, 0x00,  // .Logical Maximum (255)
        0x75, 0x08,  // .Report Size (8)
        0x95, 0x02,  // .Report Count (2)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x06, 0x04, 0xFF,  // .Usage Page (Vendor Usage Page 0xff04)
        0x85, 0x02,  // .Report ID (2)
        0x09, 0x24,  // .Usage (Vendor Usage 0x24)
        0x95, 0x24,  // .Report Count (36)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0xA3,  // .Report ID (163)
        0x09, 0x25,  // .Usage (Vendor Usage 0x25)
        0x95, 0x30,  // .Report Count (48)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x05,  // .Report ID (5)
        0x09, 0x26,  // .Usage (Vendor Usage 0x26)
        0x95, 0x28,  // .Report Count (40)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x06,  // .Report ID (6)
        0x09, 0x27,  // .Usage (Vendor Usage 0x27)
        0x95, 0x34,  // .Report Count (52)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x07,  // .Report ID (7)
        0x09, 0x28,  // .Usage (Vendor Usage 0x28)
        0x95, 0x30,  // .Report Count (48)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x08,  // .Report ID (8)
        0x09, 0x29,  // .Usage (Vendor Usage 0x29)
        0x95, 0x2F,  // .Report Count (47)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x09,  // .Report ID (9)
        0x09, 0x2A,  // .Usage (Vendor Usage 0x2a)
        0x95, 0x13,  // .Report Count (19)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x06, 0x03, 0xFF,  // .Usage Page (Vendor Usage Page 0xff03)
        0x85, 0x03,  // .Report ID (3)
        0x09, 0x21,  // .Usage (Vendor Usage 0x21)
        0x95, 0x26,  // .Report Count (38)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x04,  // .Report ID (4)
        0x09, 0x22,  // .Usage (Vendor Usage 0x22)
        0x95, 0x2E,  // .Report Count (46)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0xF0,  // .Report ID (240)
        0x09, 0x47,  // .Usage (Vendor Usage 0x47)
        0x95, 0x3F,  // .Report Count (63)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0xF1,  // .Report ID (241)
        0x09, 0x48,  // .Usage (Vendor Usage 0x48)
        0x95, 0x3F,  // .Report Count (63)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0xF2,  // .Report ID (242)
        0x09, 0x49,  // .Usage (Vendor Usage 0x49)
        0x95, 0x0F,  // .Report Count (15)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x06, 0x00, 0xFF,  // .Usage Page (Vendor Defined Page 1)
        0x85, 0x11,  // .Report ID (17)
        0x09, 0x20,  // .Usage (Vendor Usage 0x20)
        0x15, 0x00,  // .Logical Minimum (0)
        0x26, 0xFF, 0x00,  // .Logical Maximum (255)
        0x75, 0x08,  // .Report Size (8)
        0x95, 0x4D,  // .Report Count (77)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x21,  // .Usage (Vendor Usage 0x21)
        0x91, 0x02,  // .Output (Data,Var,Abs)
        0x85, 0x12,  // .Report ID (18)
        0x09, 0x22,  // .Usage (Vendor Usage 0x22)
        0x95, 0x8D,  // .Report Count (141)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x23,  // .Usage (Vendor Usage 0x23)
        0x91, 0x02,  // .Output (Data,Var,Abs)
        0x85, 0x13,  // .Report ID (19)
        0x09, 0x24,  // .Usage (Vendor Usage 0x24)
        0x95, 0xCD,  // .Report Count (205)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x25,  // .Usage (Vendor Usage 0x25)
        0x91, 0x02,  // .Output (Data,Var,Abs)
        0x85, 0x14,  // .Report ID (20)
        0x09, 0x26,  // .Usage (Vendor Usage 0x26)
        0x96, 0x0D, 0x01,  // .Report Count (269)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x27,  // .Usage (Vendor Usage 0x27)
        0x91, 0x02,  // .Output (Data,Var,Abs)
        0x85, 0x15,  // .Report ID (21)
        0x09, 0x28,  // .Usage (Vendor Usage 0x28)
        0x96, 0x4D, 0x01,  // .Report Count (333)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x29,  // .Usage (Vendor Usage 0x29)
        0x91, 0x02,  // .Output (Data,Var,Abs)
        0x85, 0x16,  // .Report ID (22)
        0x09, 0x2A,  // .Usage (Vendor Usage 0x2a)
        0x96, 0x8D, 0x01,  // .Report Count (397)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x2B,  // .Usage (Vendor Usage 0x2b)
        0x91, 0x02,  // .Output (Data,Var,Abs)
        0x85, 0x17,  // .Report ID (23)
        0x09, 0x2C,  // .Usage (Vendor Usage 0x2c)
        0x96, 0xCD, 0x01,  // .Report Count (461)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x2D,  // .Usage (Vendor Usage 0x2d)
        0x91, 0x02,  // .Output (Data,Var,Abs)
        0x85, 0x18,  // .Report ID (24)
        0x09, 0x2E,  // .Usage (Vendor Usage 0x2e)
        0x96, 0x0D, 0x02,  // .Report Count (525)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x2F,  // .Usage (Vendor Usage 0x2f)
        0x91, 0x02,  // .Output (Data,Var,Abs)
        0x85, 0x19,  // .Report ID (25)
        0x09, 0x30,  // .Usage (Vendor Usage 0x30)
        0x96, 0x22, 0x02,  // .Report Count (546)
        0x81, 0x02,  // .Input (Data,Var,Abs)
        0x09, 0x31,  // .Usage (Vendor Usage 0x31)
        0x91, 0x02,  // .Output (Data,Var,Abs)
        0x06, 0x80, 0xFF,  // .Usage Page (Vendor Usage Page 0xff80)
        0x85, 0x82,  // .Report ID (130)
        0x09, 0x22,  // .Usage (Vendor Usage 0x22)
        0x95, 0x3F,  // .Report Count (63)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x83,  // .Report ID (131)
        0x09, 0x23,  // .Usage (Vendor Usage 0x23)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x84,  // .Report ID (132)
        0x09, 0x24,  // .Usage (Vendor Usage 0x24)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x90,  // .Report ID (144)
        0x09, 0x30,  // .Usage (Vendor Usage 0x30)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x91,  // .Report ID (145)
        0x09, 0x31,  // .Usage (Vendor Usage 0x31)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x92,  // .Report ID (146)
        0x09, 0x32,  // .Usage (Vendor Usage 0x32)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0x93,  // .Report ID (147)
        0x09, 0x33,  // .Usage (Vendor Usage 0x33)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0xA0,  // .Report ID (160)
        0x09, 0x40,  // .Usage (Vendor Usage 0x40)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0x85, 0xA4,  // .Report ID (164)
        0x09, 0x44,  // .Usage (Vendor Usage 0x44)
        0xB1, 0x02,  // .Feature (Data,Var,Abs)
        0xC0,  // End Collection
    ]

    /// Feature report 0x05: motion calibration, Bluetooth layout, signed
    /// with a CRC (seed 0xA3). A real controller's.
    static let bluetoothCalibration: [UInt8] = [
        0x05, 0x1E, 0x00, 0x05, 0x00, 0xE2, 0xFF, 0xF2, 0x22, 0xBE, 0x22, 0x8D, 0x22, 0x4F,
        0xDD, 0x4D, 0xDD, 0x39, 0xDD, 0x1C, 0x02, 0x1C, 0x02, 0xE3, 0x1F, 0x8B, 0xDF, 0x8C, 0x1E,
        0xB4, 0xDE, 0x30, 0x20, 0x71, 0xE0, 0x10, 0x00, 0xCA, 0xFC, 0x64, 0x4D,
    ]

    /// Feature report 0xA3: firmware build date, hardware and firmware
    /// versions. A real controller's.
    static let firmwareInfo: [UInt8] = [
        0xA3, 0x41, 0x70, 0x72, 0x20, 0x20, 0x38, 0x20, 0x32, 0x30, 0x31, 0x34, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x30, 0x39, 0x3A, 0x34, 0x36, 0x3A, 0x30, 0x36, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x43, 0x03, 0x00, 0x00, 0x00, 0x51, 0x00, 0x05,
        0x00, 0x00, 0x80, 0x03, 0x00,
    ]

    /// The accelerometer while lying flat: 1 g up, with the calibration
    /// above. The PS3 controller's own motion isn't relayed.
    private static let restingAcceleration: (x: Int16, y: Int16, z: Int16) = (0, 7820, 0)

    /// The descriptor, read for its report sizes.
    public let descriptor = HIDReportDescriptor(reportDescriptor)

    /// Whether it sends the full report 0x11 instead of the short 0x01.
    public private(set) var sendsFullReports = false

    /// Counts reports, in the six high bits of the third button byte.
    private var counter: UInt8 = 0

    public init() {}

    // MARK: - Input

    /// The input report for `pad`, starting with its ID, without the HIDP
    /// header. `timestamp` counts in units of 16/3 µs and wraps.
    public func inputReport(_ pad: PadState, timestamp: UInt16) -> [UInt8] {
        counter = (counter &+ 1) & 0x3F
        let buttons = buttonBytes(pad)
        guard sendsFullReports else {
            return [0x01, pad.leftX, pad.leftY, pad.rightX, pad.rightY, buttons.0, buttons.1, buttons.2, pad.l2, pad.r2]
        }

        var report = [UInt8](repeating: 0, count: 78)
        report[0] = 0x11
        // HID and CRC on, report as often as asked.
        report[1] = 0xC0
        // The report common with USB starts at 3.
        let common = 3
        report[common + 0] = pad.leftX
        report[common + 1] = pad.leftY
        report[common + 2] = pad.rightX
        report[common + 3] = pad.rightY
        report[common + 4] = buttons.0
        report[common + 5] = buttons.1
        report[common + 6] = buttons.2
        report[common + 7] = pad.l2
        report[common + 8] = pad.r2
        report[common + 9] = UInt8(timestamp & 0xFF)
        report[common + 10] = UInt8(timestamp >> 8)
        // Gyro at common + 12…17 stays 0: not turning.
        let acceleration = Self.restingAcceleration
        for (index, value) in [acceleration.x, acceleration.y, acceleration.z].enumerated() {
            let bits = UInt16(bitPattern: value)
            report[common + 18 + 2 * index] = UInt8(bits & 0xFF)
            report[common + 19 + 2 * index] = UInt8(bits >> 8)
        }
        report[common + 29] = batteryByte(pad)
        // One touch report, both fingers up.
        report[35] = 1
        report[36] = counter
        report[37] = 0x80
        report[41] = 0x80

        report.removeLast(4)
        report.appendLittleEndian(crc32(seed: 0xA1, report))
        return report
    }

    /// The three button bytes: the hat and face buttons, the shoulders and
    /// sticks, then PS, touchpad and the report counter.
    private func buttonBytes(_ pad: PadState) -> (UInt8, UInt8, UInt8) {
        let b = pad.buttons
        let up = b.contains(.up) && !b.contains(.down)
        let down = b.contains(.down) && !b.contains(.up)
        let right = b.contains(.right) && !b.contains(.left)
        let left = b.contains(.left) && !b.contains(.right)
        let hat: UInt8 = switch (up, right, down, left) {
        case (true, true, _, _): 1
        case (_, true, true, _): 3
        case (_, _, true, true): 5
        case (true, _, _, true): 7
        case (true, _, _, _): 0
        case (_, true, _, _): 2
        case (_, _, true, _): 4
        case (_, _, _, true): 6
        default: 8
        }
        func bit(_ button: PadButtons, _ shift: UInt8) -> UInt8 { b.contains(button) ? 1 << shift : 0 }
        let first = hat | bit(.square, 4) | bit(.cross, 5) | bit(.circle, 6) | bit(.triangle, 7)
        let second = bit(.l1, 0) | bit(.r1, 1) | bit(.l2, 2) | bit(.r2, 3)
            | bit(.share, 4) | bit(.options, 5) | bit(.l3, 6) | bit(.r3, 7)
        let third = bit(.ps, 0) | bit(.touchpad, 1) | counter << 2
        return (first, second, third)
    }

    /// Status byte 0: charge 0…10 in the low nibble (11: plugged in and
    /// full), bit 4 for the cable.
    private func batteryByte(_ pad: PadState) -> UInt8 {
        let level = UInt8(min(Int(pad.battery) / 10, 10))
        guard pad.isPluggedIn else { return level }
        return 0x10 | (pad.isCharging ? level : 11)
    }

    // MARK: - Feature reports

    /// The feature report with `id`, starting with the ID, or `nil` when the
    /// controller has none. Reading the calibration — 0x02 the USB way, 0x05
    /// the Bluetooth way — turns on the full input report.
    public func featureReport(_ id: UInt8) -> [UInt8]? {
        switch id {
        case 0x02:
            sendsFullReports = true
            return Self.usbCalibration
        case 0x05:
            sendsFullReports = true
            return Self.bluetoothCalibration
        case 0xA3:
            return Self.firmwareInfo
        default:
            // The rest it has are pairing and factory reports: zeros of the
            // right length.
            guard let size = descriptor.size(of: .feature, id: id) else { return nil }
            return [id] + [UInt8](repeating: 0, count: size)
        }
    }

    /// Report 0x02: the same calibration in USB order, which pairs each
    /// gyro axis's plus and minus instead of listing the pluses first. No
    /// CRC.
    static let usbCalibration: [UInt8] = {
        let bluetooth = bluetoothCalibration
        func value(_ index: Int) -> ArraySlice<UInt8> { bluetooth[(7 + 2 * index)..<(9 + 2 * index)] }
        // Bluetooth: pitch+, yaw+, roll+, pitch-, yaw-, roll-.
        let gyro = value(0) + value(3) + value(1) + value(4) + value(2) + value(5)
        return [0x02] + bluetooth[1..<7] + gyro + bluetooth[19..<37]
    }()

    // MARK: - Output

    /// The rumble and light an output report (0x11…0x19, from the host)
    /// asks for, or `nil` when it isn't one. Only what the report marks
    /// valid is set. An output report also turns on the full input report.
    public func feedback(fromOutputReport report: [UInt8]) -> PadFeedback? {
        guard let id = report.first, (0x11...0x19).contains(id), report.count >= 13 else { return nil }
        sendsFullReports = true
        // ID, hardware control, audio control, then what is valid.
        let valid = report[3]
        var feedback = PadFeedback()
        if valid & 0x01 != 0 {
            feedback.weakRumble = report[6]
            feedback.strongRumble = report[7]
        }
        if valid & 0x02 != 0 {
            feedback.light = PadLight(red: report[8], green: report[9], blue: report[10])
        }
        return feedback
    }
}
