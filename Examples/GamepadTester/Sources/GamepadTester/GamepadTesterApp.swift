//
//  GamepadTesterApp.swift
//  GamepadTester
//
//  A gamepad tester on NucleantHID: every controller connected, each drawn
//  live — sticks, triggers, every button — with its battery, its player
//  number and light, rumble, motion, and a log of each press as it comes.
//
//  Everything comes from `@Environment(\.gamepadManager)`; the parts of
//  the drawing take the gamepad as a plain `let` and rebuild for what they
//  read of it. The log hears presses through `observeButtons`, the way a
//  game engine would.
//

import NucleantHID
import NucleantUI

@main
struct GamepadTesterApp: NucleantApp {
    var body: some Scene {
        WindowGroup("Gamepad Tester") {
            TesterScreen()
                .background(BackgroundStyle.background)
        }
        .defaultSize(width: 1000, height: 760)
    }
}

enum Theme {
    static let accent = Color(hex: 0x4C7DFF)
    static let pad = Color(hex: 0x2A2D34)
    static let padEdge = Color(hex: 0x3A3E48)
    static let idle = Color(hex: 0x4A4F5C)
    static let lit = Color(hex: 0x6FA2FF)
    static let cross = Color(hex: 0x7CB4FF)
    static let circle = Color(hex: 0xFF6B6B)
    static let square = Color(hex: 0xF08DD8)
    static let triangle = Color(hex: 0x4FD1A5)
}
