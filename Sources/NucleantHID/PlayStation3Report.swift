//
//  PlayStation3Report.swift
//  NucleantHID
//
//  A PlayStation 3 pad (DualShock 3, Sixaxis) over USB, as a HID device:
//  what starts it sending, the buttons of its input GameController leaves
//  out, and what shows its player on its four lights. Shared, for a system
//  that reads the pad's device itself.
//
//  Plugged in, the pad sends nothing until it is started: its feature
//  reports 0xF2 and 0xF5 read, then a one-byte output report sent. One that
//  has been plugged in a while also waits for its PS button. Until it is
//  told its player, its four lights blink.
//

/// The buttons of a PlayStation 3 pad's input report that GameController
/// leaves out, Select and PS, and the reports the pad is sent.
struct PlayStation3Report: Equatable {

    /// The pad's USB vendor and product.
    static let vendorID = 0x054C
    static let productID = 0x0268

    /// Its input report's number.
    static let input: UInt8 = 0x01

    /// The feature reports read to start it, in this order, with their
    /// lengths.
    static let startFeatures: [(id: UInt8, length: Int)] = [(0xF2, 18), (0xF5, 8)]
    /// Then sent to it: output report 1, this one byte.
    static let startOutput: [UInt8] = [0x01]

    /// Select (`.options`) and PS (`.home`), those held.
    let buttons: Set<GamepadButton>

    /// The buttons held in `report`, an input report; `nil` for any other.
    init?(_ report: UnsafeBufferPointer<UInt8>) {
        guard report.count >= 5, report[0] == Self.input else { return nil }
        var buttons: Set<GamepadButton> = []
        if report[2] & 0x01 != 0 { buttons.insert(.options) }
        if report[4] & 0x01 != 0 { buttons.insert(.home) }
        self.buttons = buttons
    }

    /// The output report (report 1) that lights `player`'s light, 0…3, held
    /// steady: the first for none, so the pad doesn't blink. Its motors
    /// stay off.
    static func lights(player: Int?) -> [UInt8] {
        let light = UInt8(0x02) << UInt8((player ?? 0) % 4)
        return [
            0x01, 0xFF, 0x00, 0xFF, 0x00,
            0x00, 0x00, 0x00, 0x00, light,
            0xFF, 0x27, 0x10, 0x00, 0x32,
            0xFF, 0x27, 0x10, 0x00, 0x32,
            0xFF, 0x27, 0x10, 0x00, 0x32,
            0xFF, 0x27, 0x10, 0x00, 0x32,
            0x00, 0x00, 0x00, 0x00, 0x00,
        ]
    }
}
