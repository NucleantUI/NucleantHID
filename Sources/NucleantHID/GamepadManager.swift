//
//  GamepadManager.swift
//  NucleantHID
//
//  Every gamepad connected to the device, and the one used last.
//

import Foundation
import Observation

/// The gamepads connected to the device: one `Gamepad` for each, added when
/// it connects and removed when it goes.
///
/// Views reach it with `@Environment(\.gamepadManager)`. It is
/// `@Observable`: a view rebuilds for what it read — the list of gamepads
/// for a new one, one gamepad's stick for that stick. Create and use it on
/// the main thread; the system's input arrives there too.
@Observable
public final class GamepadManager: @unchecked Sendable {

    /// The connected gamepads, in the order they connected.
    public internal(set) var gamepads: [Gamepad] = []

    /// The gamepad used last: the one a single-player game listens to.
    public internal(set) var current: Gamepad?

    @ObservationIgnored private var buttonObservers: [(Gamepad, GamepadButton, Bool) -> Bool] = []

    @ObservationIgnored private(set) var system: GamepadSystem!

    public init() {
        system = GamepadSystem(manager: self)
    }

    /// Hear every press and release on any gamepad as it happens — how a
    /// game loop or an engine takes input without reading every button each
    /// frame. `handler` runs on the main thread right after the gamepad's
    /// state changed, with the gamepad, the button and whether it is now
    /// down; it returns whether it wants to hear more.
    public func observeButtons(_ handler: @escaping (_ gamepad: Gamepad, _ button: GamepadButton, _ isPressed: Bool) -> Bool) {
        buttonObservers.append(handler)
    }

    // MARK: - From the platform

    /// A controller connected.
    func connected(_ native: GamepadSystem.NativeGamepad, name: String, category: String) -> Gamepad {
        if let known = gamepads.first(where: { $0.native === native }) {
            return known
        }
        let gamepad = Gamepad(native: native, name: name, category: category)
        gamepad.manager = self
        gamepads.append(gamepad)
        if current == nil { current = gamepad }
        return gamepad
    }

    /// A controller went away.
    func disconnected(_ native: GamepadSystem.NativeGamepad) {
        guard let index = gamepads.firstIndex(where: { $0.native === native }) else { return }
        let gamepad = gamepads.remove(at: index)
        gamepad.isConnected = false
        if current === gamepad { current = gamepads.last }
    }

    /// The system made another controller the current one.
    func becameCurrent(_ native: GamepadSystem.NativeGamepad) {
        guard let gamepad = gamepads.first(where: { $0.native === native }), current !== gamepad else { return }
        current = gamepad
    }

    func gamepad(for native: GamepadSystem.NativeGamepad) -> Gamepad? {
        gamepads.first { $0.native === native }
    }

    func buttonChanged(_ gamepad: Gamepad, _ button: GamepadButton, isPressed: Bool) {
        if isPressed, current !== gamepad { current = gamepad }
        buttonObservers = buttonObservers.filter { $0(gamepad, button, isPressed) }
    }
}
