//
//  StandardGamepadTests.swift
//  NucleantHID
//
//  What the browser's system makes of a controller: its name and kind from
//  the id each browser gives it, its buttons in the standard layout, its
//  sticks the way up the other platforms have them, with no drift at rest.
//

import Testing
@testable import NucleantHID

@Suite("Browser gamepads")
struct StandardGamepadTests {

    @Test("Chrome's id: the name, then the vendor and product")
    func chrome() {
        let pad = StandardGamepad(id: "Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 09cc)")
        #expect(pad.name == "Wireless Controller")
        #expect(pad.category == "DualShock 4")
        #expect(StandardGamepad(id: "DualSense Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 0ce6)")
            == StandardGamepad(id: "54c-ce6-DualSense Wireless Controller"))
        #expect(StandardGamepad(id: "Xbox Wireless Controller (STANDARD GAMEPAD Vendor: 045e Product: 0b13)").category == "Xbox One")
        #expect(StandardGamepad(id: "PLAYSTATION(R)3 Controller (STANDARD GAMEPAD Vendor: 054c Product: 0268)").category == "DualShock 3")
    }

    @Test("Firefox's id: the vendor and product, then the name")
    func firefox() {
        let pad = StandardGamepad(id: "54c-9cc-Wireless Controller")
        #expect(pad.name == "Wireless Controller")
        #expect(pad.category == "DualShock 4")
        #expect(StandardGamepad(id: "054c-05c4-Wireless Controller").category == "DualShock 4")
        #expect(StandardGamepad(id: "54c-268-PLAYSTATION(R)3 Controller").category == "DualShock 3")
    }

    @Test("Safari's id: GameController's name for it, its kind told from that")
    func safari() {
        let pad = StandardGamepad(id: "DUALSHOCK 4 Wireless Controller Extended Gamepad")
        #expect(pad.name == "DUALSHOCK 4 Wireless Controller")
        #expect(pad.category == "DualShock 4")
        #expect(StandardGamepad(id: "DualSense Wireless Controller Extended Gamepad").category == "DualSense")
        #expect(StandardGamepad(id: "Xbox Wireless Controller Extended Gamepad").category == "Xbox One")
        #expect(StandardGamepad(id: "PLAYSTATION(R)3 Controller Extended Gamepad").category == "DualShock 3")
    }

    @Test("A controller of a kind it doesn't know is HID, its id its name")
    func unknown() {
        let pad = StandardGamepad(id: "8BitDo Pro 2")
        #expect(pad.name == "8BitDo Pro 2")
        #expect(pad.category == "HID")
        #expect(pad.category == GamepadKind.hid.rawValue)
        // Parentheses that hold no vendor or product: the name before them.
        #expect(StandardGamepad(id: "Arcade Stick (Player 1)").name == "Arcade Stick")
        #expect(StandardGamepad(id: "Arcade Stick (Player 1)").category == "HID")
        // Dashes that aren't hex ids stay in the name.
        #expect(StandardGamepad(id: "Super-Pad-Two").name == "Super-Pad-Two")
    }

    @Test("The standard layout's buttons, in their order, each once")
    func layout() {
        let buttons = StandardGamepad.buttons
        #expect(buttons.count == 18)
        #expect(Set(buttons).count == buttons.count)
        #expect(buttons[0] == .a && buttons[1] == .b && buttons[2] == .x && buttons[3] == .y)
        #expect(buttons[6] == .leftTrigger && buttons[7] == .rightTrigger)
        // Select is Share or View; start is Options or Menu.
        #expect(buttons[8] == .options && buttons[9] == .menu)
        #expect(Array(buttons[12...15]) == [.dpadUp, .dpadDown, .dpadLeft, .dpadRight])
        #expect(buttons[16] == .home && buttons[17] == .touchpad)
    }

    @Test("A stick: y up, nothing at rest, all the way at the end")
    func sticks() {
        // The standard layout's y runs down; NucleantHID's up.
        #expect(StandardGamepad.stick(x: 0, y: -1) == SIMD2(0, 1))
        #expect(StandardGamepad.stick(x: 1, y: 1) == SIMD2(1, -1))
        #expect(StandardGamepad.stick(x: -1, y: 0) == SIMD2(-1, 0))
        // Drift at rest is nothing.
        #expect(StandardGamepad.stick(x: 0.06, y: -0.09) == .zero)
        // Past the dead zone, the rest of the way is spread over 0…1.
        let half = StandardGamepad.stick(x: 0.55, y: 0)
        #expect(abs(half.x - 0.5) < 0.0001)
        #expect(StandardGamepad.stick(x: 1.2, y: 0) == SIMD2(1, 0))
    }
}
