//
//  PadState.swift
//  PadBridge
//
//  What passes through the bridge: the controller's state one way, rumble
//  and light the other. In neither controller's format: the PS3 controller
//  reads into it, the DualShock 4 writes out of it.
//

/// The buttons of a PlayStation controller.
public struct PadButtons: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let square = PadButtons(rawValue: 1 << 0)
    public static let cross = PadButtons(rawValue: 1 << 1)
    public static let circle = PadButtons(rawValue: 1 << 2)
    public static let triangle = PadButtons(rawValue: 1 << 3)
    public static let l1 = PadButtons(rawValue: 1 << 4)
    public static let r1 = PadButtons(rawValue: 1 << 5)
    public static let l2 = PadButtons(rawValue: 1 << 6)
    public static let r2 = PadButtons(rawValue: 1 << 7)
    /// Select on a PS3 controller.
    public static let share = PadButtons(rawValue: 1 << 8)
    /// Start on a PS3 controller.
    public static let options = PadButtons(rawValue: 1 << 9)
    public static let l3 = PadButtons(rawValue: 1 << 10)
    public static let r3 = PadButtons(rawValue: 1 << 11)
    public static let ps = PadButtons(rawValue: 1 << 12)
    public static let touchpad = PadButtons(rawValue: 1 << 13)
    public static let up = PadButtons(rawValue: 1 << 14)
    public static let right = PadButtons(rawValue: 1 << 15)
    public static let down = PadButtons(rawValue: 1 << 16)
    public static let left = PadButtons(rawValue: 1 << 17)
}

/// A controller's input at one moment.
public struct PadState: Equatable, Sendable {

    /// Sticks: 0 is left/up, 255 right/down, 128 centred.
    public var leftX: UInt8 = 0x80
    public var leftY: UInt8 = 0x80
    public var rightX: UInt8 = 0x80
    public var rightY: UInt8 = 0x80

    /// How far L2 and R2 are pressed, 0…255.
    public var l2: UInt8 = 0
    public var r2: UInt8 = 0

    public var buttons: PadButtons = []

    /// Battery charge, 0…100.
    public var battery: UInt8 = 100
    /// Whether a cable is in.
    public var isPluggedIn = false
    /// Whether it is charging: plugged in and not full yet.
    public var isCharging = false

    public init() {}

    /// Nothing pressed, sticks centred; the battery as in `self`.
    public var released: PadState {
        var state = PadState()
        state.battery = battery
        state.isPluggedIn = isPluggedIn
        state.isCharging = isCharging
        return state
    }
}

/// A colour of a controller's light bar.
public struct PadLight: Equatable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

/// What the host asks of the controller: rumble and light. A field it
/// didn't set is `nil`.
public struct PadFeedback: Equatable, Sendable {
    /// The big, slow motor (left), 0…255.
    public var strongRumble: UInt8?
    /// The small, fast motor (right), 0…255.
    public var weakRumble: UInt8?
    public var light: PadLight?

    public init(strongRumble: UInt8? = nil, weakRumble: UInt8? = nil, light: PadLight? = nil) {
        self.strongRumble = strongRumble
        self.weakRumble = weakRumble
        self.light = light
    }
}
