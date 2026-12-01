//
//  Sixaxis.swift
//  PadBridge
//
//  The controller in the player's hands: a PS3 controller (Sixaxis /
//  DualShock 3). Connected over Bluetooth it sends nothing until the host
//  enables its reports; over USB it is told which host to connect to.
//

/// A PS3 controller's reports: its input read into a `PadState`, the
/// output that sets its LEDs and rumble, and its USB pairing reports.
public final class Sixaxis {

    public static let vendorID: UInt16 = 0x054C
    public static let productID: UInt16 = 0x0268

    /// Feature report 0xF4 that starts the controller's input reports over
    /// Bluetooth.
    public static let enableReports: [UInt8] = [0xF4, 0x42, 0x03, 0x00, 0x00]

    /// The state from the last input report.
    public private(set) var pad = PadState()

    public init() {}

    // MARK: - Input

    /// Read an input report (ID 0x01, 49 bytes with the ID) into `pad`.
    /// False when it isn't one — or is the empty report a controller on
    /// Bluetooth sends now and then (second byte 0xFF), which says nothing
    /// about its state.
    @discardableResult
    public func read(_ report: [UInt8]) -> Bool {
        guard report.count >= 49, report[0] == 0x01, report[1] != 0xFF else { return false }
        var state = PadState()

        let first = report[2]
        let second = report[3]
        func set(_ button: PadButtons, _ byte: UInt8, _ mask: UInt8) {
            if byte & mask != 0 { state.buttons.insert(button) }
        }
        set(.share, first, 0x01)       // Select
        set(.l3, first, 0x02)
        set(.r3, first, 0x04)
        set(.options, first, 0x08)     // Start
        set(.up, first, 0x10)
        set(.right, first, 0x20)
        set(.down, first, 0x40)
        set(.left, first, 0x80)
        set(.l2, second, 0x01)
        set(.r2, second, 0x02)
        set(.l1, second, 0x04)
        set(.r1, second, 0x08)
        set(.triangle, second, 0x10)
        set(.circle, second, 0x20)
        set(.cross, second, 0x40)
        set(.square, second, 0x80)
        set(.ps, report[4], 0x01)

        state.leftX = report[6]
        state.leftY = report[7]
        state.rightX = report[8]
        state.rightY = report[9]

        // Pressure of every button is in 14…25; L2 and R2 are 18 and 19.
        // Controllers without pressure sensors report 0 even when pressed.
        state.l2 = report[18] > 0 || !state.buttons.contains(.l2) ? report[18] : 0xFF
        state.r2 = report[19] > 0 || !state.buttons.contains(.r2) ? report[19] : 0xFF

        // 0…5 discharging, 0xEE charging, 0xEF charged.
        let battery = report[30]
        if battery >= 0xEE {
            state.isPluggedIn = true
            state.isCharging = battery == 0xEE
            state.battery = 100
        } else {
            let levels: [UInt8] = [0, 1, 25, 50, 75, 100]
            state.battery = levels[Int(min(battery, 5))]
        }

        pad = state
        return true
    }

    // MARK: - Output

    /// Output report 0x01: `leds` lights LED 1…4 by its bits 0…3; the big
    /// motor runs at `strongRumble`, the small one is on or off.
    public func outputReport(leds: UInt8, strongRumble: UInt8, weakRumble: UInt8) -> [UInt8] {
        var report: [UInt8] = [
            0x01,
            // Rumble: padding, small motor duration and on/off, big motor
            // duration and force. 0xFF runs until told otherwise.
            0x01, 0xFF, weakRumble > 0 ? 0x01 : 0x00, 0xFF, strongRumble,
            0x00, 0x00, 0x00, 0x00,
            (leds & 0x0F) << 1,
        ]
        // Each LED: on for good, a full duty cycle.
        for _ in 0..<4 {
            report += [0xFF, 0x27, 0x10, 0x00, 0x32]
        }
        report += [0x00, 0x00, 0x00, 0x00, 0x00]
        return report
    }

    // MARK: - USB pairing

    /// Feature report 0xF5, as hidraw sends it (8 bytes, the ID first), that
    /// makes the controller connect to the host at `address` from now on.
    /// The controller reads the address from byte 2.
    public static func setHostRequest(_ address: BluetoothAddress) -> [UInt8] {
        [0xF5, 0x01] + address.bytes
    }

    /// The host a controller connects to, from its feature report 0xF5 as
    /// hidraw reads it (8 bytes): the address is at byte 2.
    public static func host(fromReport report: [UInt8]) -> BluetoothAddress? {
        guard report.count >= 8 else { return nil }
        return BluetoothAddress(bytes: report[2..<8])
    }

    /// The controller's own address, from its feature report 0xF2 (18 bytes
    /// with the ID).
    public static func address(fromReport report: [UInt8]) -> BluetoothAddress? {
        guard report.count >= 10 else { return nil }
        return BluetoothAddress(bytes: report[4..<10])
    }

    /// Whether a hidraw device's `uevent` is a PS3 controller on USB.
    public static func isUSBController(uevent: String) -> Bool {
        uevent.split(whereSeparator: \.isNewline).contains { line in
            line.uppercased() == "HID_ID=0003:0000054C:00000268"
        }
    }
}
