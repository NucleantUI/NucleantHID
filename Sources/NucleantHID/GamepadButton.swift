//
//  GamepadButton.swift
//  NucleantHID
//

/// A button of a gamepad, by where it is rather than what it is called:
/// `.a` is the bottom face button — Cross on a PlayStation controller, A on
/// an Xbox one.
public enum GamepadButton: Int, CaseIterable, Sendable {
    /// The bottom face button: Cross, A.
    case a = 0
    /// The right face button: Circle, B.
    case b = 1
    /// The left face button: Square, X.
    case x = 2
    /// The top face button: Triangle, Y.
    case y = 3
    case leftShoulder = 4
    case rightShoulder = 5
    /// Pressed past its threshold; how far is `Gamepad.leftTrigger`.
    case leftTrigger = 6
    case rightTrigger = 7
    /// The left stick pressed in: L3.
    case leftThumbstick = 8
    /// The right stick pressed in: R3.
    case rightThumbstick = 9
    case dpadUp = 10
    case dpadDown = 11
    case dpadLeft = 12
    case dpadRight = 13
    /// Options, Menu, +.
    case menu = 14
    /// Share, Create, View, -.
    case options = 15
    /// PS, Xbox, Home.
    case home = 16
    /// The touchpad of a DualShock 4 or DualSense, clicked.
    case touchpad = 17
    /// The Share button of an Xbox Series controller.
    case share = 18
}

/// The kind of controller, as the system names it. A gamepad's `category`
/// holds the name even when it is none of these.
public enum GamepadKind: String, Sendable {
    /// A PS3 controller (DualShock 3, Sixaxis). GameController has no name
    /// for it: it is NucleantHID's, for one it reads the device of.
    case dualShock3 = "DualShock 3"
    case dualShock4 = "DualShock 4"
    case dualSense = "DualSense"
    case xboxOne = "Xbox One"
    /// Made for iPhone/iPad/Mac: the generic layout.
    case mfi = "MFi"
    case hid = "HID"
    case arcadeStick = "Arcade Stick"

    /// Whether its face buttons are the PlayStation symbols.
    public var isPlayStation: Bool {
        self == .dualShock3 || self == .dualShock4 || self == .dualSense
    }
}

/// Whether a gamepad's battery is charging.
public enum GamepadBatteryState: Int, Sendable {
    case unknown = -1
    case discharging = 0
    case charging = 1
    case full = 2
}
