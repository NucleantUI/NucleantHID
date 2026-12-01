//
//  GamepadSystem+iOS.swift
//  NucleantHID
//
//  iOS and iPadOS: GameController, as on macOS. Every controller the system
//  knows — DualShock 4 and DualSense, Xbox, MFi, and the Pi pad bridge,
//  which is a DualShock 4 to it — as a `GCController` with an extended
//  gamepad profile. Rumble goes through the controller's haptics
//  (CoreHaptics). Everything arrives on the main queue.
//

#if os(iOS)
import CoreHaptics
import Foundation
import GameController
import NucleantUI

final class GamepadSystem: NSObject, GamepadSystemPlatform {

    typealias NativeGamepad = GCController

    /// Owns this system.
    private unowned let manager: GamepadManager

    private var hapticEngines: [ObjectIdentifier: CHHapticEngine] = [:]
    private var hapticPlayers: [ObjectIdentifier: CHHapticPatternPlayer] = [:]

    init(manager: GamepadManager) {
        self.manager = manager
        super.init()
        // GameController posts these on the main thread.
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(didConnect), name: .GCControllerDidConnect, object: nil)
        center.addObserver(self, selector: #selector(didDisconnect), name: .GCControllerDidDisconnect, object: nil)
        center.addObserver(self, selector: #selector(didBecomeCurrent), name: .GCControllerDidBecomeCurrent, object: nil)
        for controller in GCController.controllers() {
            connect(controller)
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func didConnect(_ note: Notification) {
        if let controller = note.object as? GCController { connect(controller) }
    }

    @objc private func didDisconnect(_ note: Notification) {
        if let controller = note.object as? GCController { disconnect(controller) }
    }

    @objc private func didBecomeCurrent(_ note: Notification) {
        if let controller = note.object as? GCController { manager.becameCurrent(controller) }
    }

    // MARK: - Connecting

    func connect(_ controller: GCController) {
        guard let profile = controller.extendedGamepad else { return }
        let gamepad = manager.connected(controller, name: controller.vendorName ?? "Game Controller", category: controller.productCategory)
        gamepad.describe(
            buttons: Self.buttons(of: profile),
            light: controller.light.map { Color(red: $0.color.red, green: $0.color.green, blue: $0.color.blue) },
            hasRumble: controller.haptics != nil,
            hasMotion: controller.motion != nil,
            playerIndex: controller.playerIndex == .indexUnset ? nil : controller.playerIndex.rawValue
        )
        read(profile, into: gamepad)
        readBattery(controller, into: gamepad)

        profile.valueChangedHandler = { [weak self, weak gamepad] profile, _ in
            guard let self, let gamepad else { return }
            read(profile, into: gamepad)
            readBattery(controller, into: gamepad)
        }
        controller.motion?.valueChangedHandler = { [weak gamepad] motion in
            guard let gamepad else { return }
            gamepad.updateMotion(
                gravity: SIMD3(Float(motion.gravity.x), Float(motion.gravity.y), Float(motion.gravity.z)),
                rotationRate: motion.hasRotationRate
                    ? SIMD3(Float(motion.rotationRate.x), Float(motion.rotationRate.y), Float(motion.rotationRate.z))
                    : .zero
            )
        }
    }

    func disconnect(_ controller: GCController) {
        controller.extendedGamepad?.valueChangedHandler = nil
        controller.motion?.valueChangedHandler = nil
        hapticPlayers[ObjectIdentifier(controller)] = nil
        hapticEngines.removeValue(forKey: ObjectIdentifier(controller))?.stop()
        manager.disconnected(controller)
    }

    // MARK: - Reading

    /// The profile's state into the gamepad.
    func read(_ profile: GCExtendedGamepad, into gamepad: Gamepad) {
        var pressed: Set<GamepadButton> = []
        func check(_ input: GCControllerButtonInput?, _ button: GamepadButton) {
            if input?.isPressed == true { pressed.insert(button) }
        }
        check(profile.buttonA, .a)
        check(profile.buttonB, .b)
        check(profile.buttonX, .x)
        check(profile.buttonY, .y)
        check(profile.leftShoulder, .leftShoulder)
        check(profile.rightShoulder, .rightShoulder)
        check(profile.leftTrigger, .leftTrigger)
        check(profile.rightTrigger, .rightTrigger)
        check(profile.leftThumbstickButton, .leftThumbstick)
        check(profile.rightThumbstickButton, .rightThumbstick)
        check(profile.dpad.up, .dpadUp)
        check(profile.dpad.down, .dpadDown)
        check(profile.dpad.left, .dpadLeft)
        check(profile.dpad.right, .dpadRight)
        check(profile.buttonMenu, .menu)
        check(profile.buttonOptions, .options)
        check(profile.buttonHome, .home)
        if let dualShock = profile as? GCDualShockGamepad {
            check(dualShock.touchpadButton, .touchpad)
        } else if let dualSense = profile as? GCDualSenseGamepad {
            check(dualSense.touchpadButton, .touchpad)
        } else if let xbox = profile as? GCXboxGamepad {
            check(xbox.buttonShare, .share)
        }

        gamepad.update(
            pressed: pressed,
            leftStick: SIMD2(profile.leftThumbstick.xAxis.value, profile.leftThumbstick.yAxis.value),
            rightStick: SIMD2(profile.rightThumbstick.xAxis.value, profile.rightThumbstick.yAxis.value),
            leftTrigger: profile.leftTrigger.value,
            rightTrigger: profile.rightTrigger.value
        )
    }

    private func readBattery(_ controller: GCController, into gamepad: Gamepad) {
        guard let battery = controller.battery else { return }
        gamepad.updateBattery(
            level: battery.batteryLevel,
            state: GamepadBatteryState(rawValue: battery.batteryState.rawValue) ?? .unknown
        )
    }

    /// The buttons a profile has: the extended gamepad's, less the optional
    /// ones it lacks, plus those of its kind.
    static func buttons(of profile: GCExtendedGamepad) -> [GamepadButton] {
        var buttons: [GamepadButton] = [
            .a, .b, .x, .y, .leftShoulder, .rightShoulder, .leftTrigger, .rightTrigger,
            .dpadUp, .dpadDown, .dpadLeft, .dpadRight, .menu,
        ]
        if profile.leftThumbstickButton != nil { buttons.append(.leftThumbstick) }
        if profile.rightThumbstickButton != nil { buttons.append(.rightThumbstick) }
        if profile.buttonOptions != nil { buttons.append(.options) }
        if profile.buttonHome != nil { buttons.append(.home) }
        if profile is GCDualShockGamepad || profile is GCDualSenseGamepad { buttons.append(.touchpad) }
        if let xbox = profile as? GCXboxGamepad, xbox.buttonShare != nil { buttons.append(.share) }
        return buttons.sorted { $0.rawValue < $1.rawValue }
    }

    // MARK: - Telling the controller

    func setPlayerIndex(_ index: Int?, of gamepad: Gamepad) {
        gamepad.native.playerIndex = index.flatMap(GCControllerPlayerIndex.init(rawValue:)) ?? .indexUnset
    }

    func setLight(_ color: Color, of gamepad: Gamepad) {
        gamepad.native.light?.color = GCColor(red: color.red, green: color.green, blue: color.blue)
    }

    func rumble(_ gamepad: Gamepad, intensity: Float, duration: Duration) {
        let key = ObjectIdentifier(gamepad.native)
        do {
            if let player = hapticPlayers.removeValue(forKey: key) {
                try? player.stop(atTime: CHHapticTimeImmediate)
            }
            guard intensity > 0 else { return }
            let engine: CHHapticEngine
            if let known = hapticEngines[key] {
                engine = known
            } else {
                guard let created = gamepad.native.haptics?.createEngine(withLocality: .default) else { return }
                engine = created
                hapticEngines[key] = engine
            }
            try engine.start()
            let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
            let pattern = try CHHapticPattern(events: [
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity)],
                    relativeTime: 0,
                    duration: seconds
                ),
            ], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
            hapticPlayers[key] = player
        } catch {
            // A controller that can't rumble now: nothing to do.
        }
    }

    func setMotionActive(_ active: Bool, of gamepad: Gamepad) {
        guard let motion = gamepad.native.motion, motion.sensorsRequireManualActivation else { return }
        motion.sensorsActive = active
    }
}
#endif
