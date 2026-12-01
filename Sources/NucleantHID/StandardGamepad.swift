//
//  StandardGamepad.swift
//  NucleantHID
//
//  A controller as a browser's Gamepad API reports it: its `id`, and its
//  buttons and axes in the "standard" layout the browsers map the
//  controllers they know to. The browser's system
//  (`GamepadSystem+Wasm.swift`) reads through this. Nothing in it is of a
//  platform, so the tests read it on every one.
//

/// What a browser says of one controller, as NucleantHID has it.
struct StandardGamepad: Equatable {

    /// What the controller calls itself, without what the browser adds
    /// round it: "Wireless Controller", "DUALSHOCK 4 Wireless Controller".
    let name: String

    /// Its kind, named as GameController names it: "DualShock 4",
    /// "DualSense", "Xbox One"; "HID" for one it doesn't know.
    let category: String

    /// From the browser's `id` for the controller. Chrome puts the vendor
    /// and product after the name — "Wireless Controller (STANDARD GAMEPAD
    /// Vendor: 054c Product: 09cc)" — Firefox before it —
    /// "54c-9cc-Wireless Controller" — and Safari gives the name GameController
    /// has for it, then " Extended Gamepad".
    init(id: String) {
        var name = Substring(id)
        var vendor: UInt16?
        var product: UInt16?
        let dashed = name.split(separator: "-", maxSplits: 2, omittingEmptySubsequences: false)
        if dashed.count == 3, dashed[0].count <= 4, dashed[1].count <= 4,
           let v = UInt16(dashed[0], radix: 16), let p = UInt16(dashed[1], radix: 16) {
            vendor = v
            product = p
            name = dashed[2]
        } else if name.hasSuffix(")"), let open = name.lastIndex(of: "(") {
            let words = name[name.index(after: open)...].dropLast().split(separator: " ")
            func value(after label: String) -> UInt16? {
                guard let at = words.firstIndex(of: Substring(label)), at + 1 < words.endIndex else { return nil }
                return UInt16(words[at + 1], radix: 16)
            }
            vendor = value(after: "Vendor:")
            product = value(after: "Product:")
            name = name[..<open]
            while name.last == " " { name = name.dropLast() }
        }
        if name.hasSuffix(" Extended Gamepad") {
            name = name.dropLast(" Extended Gamepad".count)
        }
        self.name = String(name)
        category = StandardGamepad.category(vendor: vendor, product: product, name: String(name))
    }

    /// The kind of controller made by `vendor` as `product`, or, when the
    /// browser doesn't say, the one `name` names.
    static func category(vendor: UInt16?, product: UInt16?, name: String) -> String {
        let kind: GamepadKind? = switch (vendor, product) {
        case (0x054C?, 0x0268?): .dualShock3
        case (0x054C?, 0x05C4?), (0x054C?, 0x09CC?), (0x054C?, 0x0BA0?): .dualShock4
        case (0x054C?, 0x0CE6?), (0x054C?, 0x0DF2?): .dualSense
        case (0x045E?, _): .xboxOne
        default:
            switch name.lowercased() {
            case let lower where lower.contains("playstation(r)3") || lower.contains("dualshock 3"): .dualShock3
            case let lower where lower.contains("dualshock"): .dualShock4
            case let lower where lower.contains("dualsense"): .dualSense
            case let lower where lower.contains("xbox"): .xboxOne
            default: nil
            }
        }
        return (kind ?? .hid).rawValue
    }

    /// The standard layout's buttons, in the order of the Gamepad API's
    /// `buttons`: the face buttons bottom, right, left, top; the shoulders
    /// and triggers; select (Share, View) and start (Options, Menu); the
    /// sticks pressed in; the d-pad; home; and the touchpad, which Chrome
    /// adds for a DualShock 4 or a DualSense.
    static let buttons: [GamepadButton] = [
        .a, .b, .x, .y,
        .leftShoulder, .rightShoulder, .leftTrigger, .rightTrigger,
        .options, .menu,
        .leftThumbstick, .rightThumbstick,
        .dpadUp, .dpadDown, .dpadLeft, .dpadRight,
        .home, .touchpad,
    ]

    /// How far from rest an axis has to move before it counts. A browser
    /// hands over what the stick reads, drift at rest and all;
    /// GameController doesn't.
    static let deadZone = 0.1

    /// A stick's two axes as the standard layout has them — x right, y
    /// down, each -1…1 — as NucleantHID has them: y up, each 0 within
    /// `deadZone` of rest and spread over the rest of the way past it.
    static func stick(x: Double, y: Double) -> SIMD2<Float> {
        func zoned(_ axis: Double) -> Float {
            let size = abs(axis)
            guard size > deadZone else { return 0 }
            let spread = min((size - deadZone) / (1 - deadZone), 1)
            return Float(axis < 0 ? -spread : spread)
        }
        return SIMD2(zoned(x), zoned(-y))
    }
}
