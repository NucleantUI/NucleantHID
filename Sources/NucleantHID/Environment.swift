//
//  Environment.swift
//  NucleantHID
//
//  `@Environment(\.gamepadManager)`: the gamepads every view reaches.
//

import NucleantUI

private struct GamepadManagerKey: EnvironmentKey {
    /// Made the first time a view reads it.
    static let defaultValue = GamepadManager()
}

extension EnvironmentValues {
    /// The gamepads views use:
    ///
    /// ```swift
    /// @Environment(\.gamepadManager) private var gamepads
    /// ```
    ///
    /// One for the whole app, made the first time a view reads it. A subtree
    /// can be given another with `.environment(\.gamepadManager, manager)`.
    public var gamepadManager: GamepadManager {
        get { self[GamepadManagerKey.self] }
        set { self[GamepadManagerKey.self] = newValue }
    }
}
