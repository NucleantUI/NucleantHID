//
//  GamepadSystem.swift
//  NucleantHID
//
//  What each platform's gamepad support does. Every platform file defines
//  one `GamepadSystem` conforming to this — `GamepadSystem+MacOS.swift` over
//  GameController — so the shared classes call it, and name its native
//  controller, without an `#if`.
//
//  The system watches controllers come and go and reads their input; it
//  reports back as calls on the shared classes (`GamepadManager.connected`,
//  `Gamepad.update`, …), which are what views observe.
//

import NucleantUI

protocol GamepadSystemPlatform: AnyObject {

    /// The system's object for one controller.
    associatedtype NativeGamepad: AnyObject

    /// The system for `manager`, which owns it. Controllers already
    /// connected are reported right away.
    init(manager: GamepadManager)

    func setPlayerIndex(_ index: Int?, of gamepad: Gamepad)
    func setLight(_ color: Color, of gamepad: Gamepad)
    func rumble(_ gamepad: Gamepad, intensity: Float, duration: Duration)
    func setMotionActive(_ active: Bool, of gamepad: Gamepad)
}
