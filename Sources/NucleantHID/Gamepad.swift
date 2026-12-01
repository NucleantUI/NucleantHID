//
//  Gamepad.swift
//  NucleantHID
//
//  One connected gamepad: its input as it is now, its battery, and what it
//  can be told — player number, light, rumble, motion.
//

import Foundation
import NucleantUI
import Observation

/// A connected gamepad. There is one for each controller, kept for as long
/// as it is connected, so a view can hold on to it and rebuild for the
/// properties it read — the left stick, one button — as they change.
///
/// A game loop reads it every frame: `isPressed(_:)`, the sticks and
/// triggers are always current. To hear each press as it happens instead,
/// see `GamepadManager.observeButtons(_:)`.
@Observable
public final class Gamepad: Identifiable, @unchecked Sendable {

    public let id = UUID()

    /// What the controller calls itself: "DUALSHOCK 4 Wireless Controller".
    public internal(set) var name: String

    /// The system's name for its kind: "DualShock 4", "Xbox One", "MFi" …
    /// — or "DualShock 3" for a PS3 controller, which NucleantHID names.
    public internal(set) var category: String

    /// Its kind, when it is one the system names.
    public var kind: GamepadKind? { GamepadKind(rawValue: category) }

    /// Whether it is still connected. A disconnected gamepad leaves
    /// `GamepadManager.gamepads`; one still held keeps its last state.
    public internal(set) var isConnected = true

    // MARK: Input

    /// The buttons held down now.
    public internal(set) var pressedButtons: Set<GamepadButton> = []

    /// The buttons it has.
    public internal(set) var buttons: [GamepadButton] = []

    /// The left stick: x from -1 (left) to 1 (right), y from -1 (down) to 1
    /// (up).
    public internal(set) var leftStick: SIMD2<Float> = .zero
    public internal(set) var rightStick: SIMD2<Float> = .zero

    /// How far the triggers are pressed, 0…1.
    public internal(set) var leftTrigger: Float = 0
    public internal(set) var rightTrigger: Float = 0

    public func isPressed(_ button: GamepadButton) -> Bool {
        pressedButtons.contains(button)
    }

    /// What the controller calls `button`: "Cross" on a DualShock 4, "A" on
    /// an Xbox controller.
    public func label(for button: GamepadButton) -> String {
        button.defaultLabel(for: kind)
    }

    // MARK: Battery

    /// Charge, 0…1; `nil` when it doesn't say.
    public internal(set) var batteryLevel: Float?
    public internal(set) var batteryState = GamepadBatteryState.unknown

    // MARK: Player and light

    /// The player it belongs to, 0…3, shown on the controller where it can
    /// (its player LEDs, its light's colour); `nil` for none.
    public var playerIndex: Int? {
        get { storedPlayerIndex }
        set {
            storedPlayerIndex = newValue
            manager?.system.setPlayerIndex(newValue, of: self)
        }
    }

    /// The colour of its light — a DualShock 4's light bar; `nil` when it
    /// has none. Setting it on a gamepad without one does nothing.
    public var light: Color? {
        get { storedLight }
        set {
            guard hasLight, let newValue else { return }
            storedLight = newValue
            manager?.system.setLight(newValue, of: self)
        }
    }

    public internal(set) var hasLight = false

    // MARK: Rumble

    public internal(set) var hasRumble = false

    /// Rumble at `intensity`, 0…1, for `duration`. A new rumble replaces one
    /// still going; 0 stops it.
    public func rumble(_ intensity: Float, for duration: Duration = .milliseconds(300)) {
        guard hasRumble else { return }
        manager?.system.rumble(self, intensity: min(max(intensity, 0), 1), duration: duration)
    }

    // MARK: Motion

    /// Whether it has motion sensors.
    public internal(set) var hasMotion = false

    /// Whether its motion sensors report. Some controllers — the DualShock
    /// 4 — only do while asked, which costs battery.
    public var isMotionActive: Bool {
        get { storedMotionActive }
        set {
            guard hasMotion else { return }
            storedMotionActive = newValue
            manager?.system.setMotionActive(newValue, of: self)
        }
    }

    /// Gravity in the controller's frame, in g.
    public internal(set) var gravity: SIMD3<Float> = .zero
    /// How fast it turns, radians per second.
    public internal(set) var rotationRate: SIMD3<Float> = .zero

    // MARK: - Internal

    @ObservationIgnored weak var manager: GamepadManager?
    @ObservationIgnored let native: GamepadSystem.NativeGamepad

    private var storedPlayerIndex: Int?
    private var storedLight: Color?
    private var storedMotionActive = false

    init(native: GamepadSystem.NativeGamepad, name: String, category: String) {
        self.native = native
        self.name = name
        self.category = category
    }

    /// Take the state the platform read. Only what changed is set, so a
    /// view rebuilds for its own part; presses and releases go to the
    /// manager's observers.
    func update(
        pressed: Set<GamepadButton>,
        leftStick: SIMD2<Float>, rightStick: SIMD2<Float>,
        leftTrigger: Float, rightTrigger: Float
    ) {
        let changed = pressed.symmetricDifference(pressedButtons)
        if !changed.isEmpty { pressedButtons = pressed }
        if leftStick != self.leftStick { self.leftStick = leftStick }
        if rightStick != self.rightStick { self.rightStick = rightStick }
        if leftTrigger != self.leftTrigger { self.leftTrigger = leftTrigger }
        if rightTrigger != self.rightTrigger { self.rightTrigger = rightTrigger }
        for button in GamepadButton.allCases where changed.contains(button) {
            manager?.buttonChanged(self, button, isPressed: pressed.contains(button))
        }
    }

    func updateBattery(level: Float?, state: GamepadBatteryState) {
        if level != batteryLevel { batteryLevel = level }
        if state != batteryState { batteryState = state }
    }

    func updateMotion(gravity: SIMD3<Float>, rotationRate: SIMD3<Float>) {
        if gravity != self.gravity { self.gravity = gravity }
        if rotationRate != self.rotationRate { self.rotationRate = rotationRate }
    }

    /// What the platform found the controller has and is set to.
    func describe(buttons: [GamepadButton], light: Color?, hasRumble: Bool, hasMotion: Bool, playerIndex: Int?) {
        self.buttons = buttons
        hasLight = light != nil
        storedLight = light
        self.hasRumble = hasRumble
        self.hasMotion = hasMotion
        storedPlayerIndex = playerIndex
    }
}

extension GamepadButton {
    /// What a controller of `kind` calls the button: the PlayStation names
    /// on a PlayStation pad, the Xbox ones on any other.
    func defaultLabel(for kind: GamepadKind?) -> String {
        let playStation = kind?.isPlayStation ?? false
        return switch self {
        case .a: playStation ? "Cross" : "A"
        case .b: playStation ? "Circle" : "B"
        case .x: playStation ? "Square" : "X"
        case .y: playStation ? "Triangle" : "Y"
        case .leftShoulder: playStation ? "L1" : "LB"
        case .rightShoulder: playStation ? "R1" : "RB"
        case .leftTrigger: playStation ? "L2" : "LT"
        case .rightTrigger: playStation ? "R2" : "RT"
        case .leftThumbstick: playStation ? "L3" : "LS"
        case .rightThumbstick: playStation ? "R3" : "RS"
        case .dpadUp: "Up"
        case .dpadDown: "Down"
        case .dpadLeft: "Left"
        case .dpadRight: "Right"
        case .menu: kind == .dualShock3 ? "Start" : playStation ? "Options" : "Menu"
        case .options: kind == .dualShock3 ? "Select" : playStation ? "Share" : "View"
        case .home: playStation ? "PS" : "Home"
        case .touchpad: "Touchpad"
        case .share: "Share"
        }
    }
}
