//
//  GamepadTests.swift
//  NucleantHID
//
//  The gamepads through the macOS backend, with a controller GameController
//  makes for tests: an extended gamepad whose buttons and sticks are set
//  from code.
//

#if os(macOS)
import GameController
import Testing
@testable import NucleantHID

@MainActor
@Suite("Gamepads")
struct GamepadTests {

    /// A manager, a test controller connected to it, and its gamepad.
    func connected() throws -> (GamepadManager, GCController, Gamepad) {
        let manager = GamepadManager()
        let controller = GCController.withExtendedGamepad()
        manager.system.connect(controller)
        let gamepad = try #require(manager.gamepad(for: controller))
        return (manager, controller, gamepad)
    }

    /// Read the controller's state again, as its change handler does.
    func reread(_ controller: GCController, _ manager: GamepadManager) throws {
        let gamepad = try #require(manager.gamepad(for: controller))
        manager.system.read(try #require(controller.extendedGamepad), into: gamepad)
    }

    @Test("A controller that connects is a gamepad, and the current one")
    func connects() throws {
        let (manager, controller, gamepad) = try connected()
        #expect(manager.gamepads.contains { $0 === gamepad })
        #expect(manager.current === gamepad)
        #expect(gamepad.category == controller.productCategory)
        #expect(gamepad.kind == .mfi)
        #expect(gamepad.isConnected)
        #expect(gamepad.buttons.contains(.a))
        #expect(gamepad.pressedButtons.isEmpty)
    }

    @Test("Connecting the same controller again keeps its gamepad")
    func connectsOnce() throws {
        let (manager, controller, gamepad) = try connected()
        manager.system.connect(controller)
        #expect(manager.gamepads.filter { $0 === gamepad }.count == 1)
    }

    @Test("Buttons, sticks and triggers read into the gamepad")
    func readsInput() throws {
        let (manager, controller, gamepad) = try connected()
        let profile = try #require(controller.extendedGamepad)
        profile.buttonA.setValue(1)
        profile.dpad.setValueForXAxis(0, yAxis: 1)
        profile.leftThumbstick.setValueForXAxis(0.5, yAxis: -1)
        profile.rightTrigger.setValue(0.75)
        try reread(controller, manager)

        #expect(gamepad.isPressed(.a))
        #expect(gamepad.isPressed(.dpadUp))
        #expect(!gamepad.isPressed(.b))
        #expect(gamepad.leftStick == SIMD2(0.5, -1))
        #expect(gamepad.rightStick == .zero)
        #expect(gamepad.rightTrigger == 0.75)
        #expect(gamepad.isPressed(.rightTrigger))
    }

    @Test("Observers hear each press and release, until they say stop")
    func observesButtons() throws {
        let (manager, controller, _) = try connected()
        let profile = try #require(controller.extendedGamepad)
        var heard: [(GamepadButton, Bool)] = []
        manager.observeButtons { _, button, isPressed in
            heard.append((button, isPressed))
            return heard.count < 2
        }

        profile.buttonX.setValue(1)
        try reread(controller, manager)
        // Nothing changed: nothing heard.
        try reread(controller, manager)
        profile.buttonX.setValue(0)
        try reread(controller, manager)
        profile.buttonY.setValue(1)
        try reread(controller, manager)

        #expect(heard.map(\.0) == [.x, .x])
        #expect(heard.map(\.1) == [true, false])
    }

    @Test("A press makes its gamepad the current one")
    func pressMakesCurrent() throws {
        let (manager, _, first) = try connected()
        let other = GCController.withExtendedGamepad()
        manager.system.connect(other)
        let second = try #require(manager.gamepad(for: other))
        #expect(manager.current === first)
        try #require(other.extendedGamepad).buttonB.setValue(1)
        try reread(other, manager)
        #expect(manager.current === second)
    }

    @Test("A controller that goes away leaves the list")
    func disconnects() throws {
        let (manager, controller, gamepad) = try connected()
        manager.system.disconnect(controller)
        #expect(manager.gamepads.isEmpty)
        #expect(!gamepad.isConnected)
        #expect(manager.current == nil)
    }

    @Test("Kinds are the system's names for them")
    func kinds() {
        #expect(GamepadKind.dualShock4.rawValue == GCProductCategoryDualShock4)
        #expect(GamepadKind.dualSense.rawValue == GCProductCategoryDualSense)
        #expect(GamepadKind.xboxOne.rawValue == GCProductCategoryXboxOne)
        #expect(GamepadKind.mfi.rawValue == GCProductCategoryMFi)
        #expect(GamepadKind.hid.rawValue == GCProductCategoryHID)
        #expect(GamepadKind.arcadeStick.rawValue == GCProductCategoryArcadeStick)
    }

    @Test("Buttons are called what the controller calls them")
    func labels() {
        #expect(GamepadButton.a.defaultLabel(for: .dualShock4) == "Cross")
        #expect(GamepadButton.a.defaultLabel(for: .xboxOne) == "A")
        #expect(GamepadButton.a.defaultLabel(for: nil) == "A")
        #expect(GamepadButton.menu.defaultLabel(for: .dualShock4) == "Options")
        #expect(GamepadButton.home.defaultLabel(for: .hid) == "Home")
        // A DualShock 3's: the PlayStation names, with Start and Select.
        #expect(GamepadKind.dualShock3.isPlayStation)
        #expect(GamepadButton.y.defaultLabel(for: .dualShock3) == "Triangle")
        #expect(GamepadButton.menu.defaultLabel(for: .dualShock3) == "Start")
        #expect(GamepadButton.options.defaultLabel(for: .dualShock3) == "Select")
        #expect(GamepadButton.home.defaultLabel(for: .dualShock3) == "PS")
    }

    @Test("A gamepad without a light or rumble ignores being asked for them")
    func withoutLightOrRumble() throws {
        let (_, _, gamepad) = try connected()
        #expect(!gamepad.hasLight)
        gamepad.light = .init(red: 1, green: 0, blue: 0)
        #expect(gamepad.light == nil)
        gamepad.rumble(1)
    }
}
#endif
