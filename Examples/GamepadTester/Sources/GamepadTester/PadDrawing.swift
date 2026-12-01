//
//  PadDrawing.swift
//  GamepadTester
//
//  The controller drawn, lit as it is used: triggers filling, shoulders,
//  the d-pad, the face buttons — PlayStation symbols on a PlayStation
//  layout, letters on the others — the sticks moving their dots, and the
//  middle buttons. Each part reads only its own input, so moving a stick
//  redraws that stick.
//

import NucleantHID
import NucleantUI

@View
struct PadDrawing {
    let gamepad: Gamepad

    static let width = 600.0
    static let height = 300.0

    var body: some View {
        let playStation = gamepad.kind?.isPlayStation ?? false
        ZStack {
            RoundedRectangle(cornerRadius: 70)
                .fill(Theme.pad)
                .overlay(RoundedRectangle(cornerRadius: 70).stroke(Theme.padEdge, lineWidth: 2))
                .frame(width: 560, height: 230)
                .position(x: 300, y: 165)

            TriggerBar(gamepad: gamepad, left: true).position(x: 115, y: 18)
            TriggerBar(gamepad: gamepad, left: false).position(x: 485, y: 18)
            PadButton(gamepad: gamepad, button: .leftShoulder, width: 110, height: 18, corner: 9).position(x: 115, y: 46)
            PadButton(gamepad: gamepad, button: .rightShoulder, width: 110, height: 18, corner: 9).position(x: 485, y: 46)

            DPad(gamepad: gamepad).position(x: 125, y: 140)
            FaceButtons(gamepad: gamepad, playStation: playStation).position(x: 475, y: 140)

            Stick(gamepad: gamepad, left: true).position(x: 220, y: 225)
            Stick(gamepad: gamepad, left: false).position(x: 380, y: 225)

            if gamepad.buttons.contains(.touchpad) {
                PadButton(gamepad: gamepad, button: .touchpad, width: 130, height: 60, corner: 10).position(x: 300, y: 115)
            }
            if gamepad.buttons.contains(.options) {
                PadButton(gamepad: gamepad, button: .options, width: 30, height: 14, corner: 7).position(x: 210, y: 95)
            }
            PadButton(gamepad: gamepad, button: .menu, width: 30, height: 14, corner: 7).position(x: 390, y: 95)
            if gamepad.buttons.contains(.home) {
                PadButton(gamepad: gamepad, button: .home, width: 26, height: 26, corner: 13).position(x: 300, y: 178)
            }
            if gamepad.buttons.contains(.share) {
                PadButton(gamepad: gamepad, button: .share, width: 20, height: 12, corner: 6).position(x: 300, y: 150)
            }
        }
        .frame(width: Self.width, height: Self.height)
    }
}

/// One button: a rounded shape, lit while held, with its name beside it
/// when there is room.
@View
struct PadButton {
    let gamepad: Gamepad
    let button: GamepadButton
    let width: Double
    let height: Double
    let corner: Double

    var body: some View {
        let pressed = gamepad.isPressed(button)
        RoundedRectangle(cornerRadius: corner)
            .fill(pressed ? Theme.lit : Theme.idle)
            .frame(width: width, height: height)
            .overlay(
                Text(gamepad.label(for: button))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(pressed ? Color.white : Color(white: 0.75))
                    .fixedSize()
                    .opacity(width >= 26 ? 1 : 0)
            )
    }
}

/// L2 or R2: a bar that fills as far as the trigger is pressed.
@View
struct TriggerBar {
    let gamepad: Gamepad
    let left: Bool

    var body: some View {
        let value = Double(left ? gamepad.leftTrigger : gamepad.rightTrigger)
        let width = 110.0
        ZStack(alignment: .leading) {
            Capsule().fill(Theme.idle)
            Capsule()
                .fill(Theme.lit)
                .frame(width: max(14, width * value))
                .opacity(value > 0 ? 1 : 0)
        }
        .frame(width: width, height: 14)
    }
}

@View
struct DPad {
    let gamepad: Gamepad

    var body: some View {
        ZStack {
            PadButton(gamepad: gamepad, button: .dpadUp, width: 30, height: 30, corner: 6).offset(x: 0, y: -34)
            PadButton(gamepad: gamepad, button: .dpadDown, width: 30, height: 30, corner: 6).offset(x: 0, y: 34)
            PadButton(gamepad: gamepad, button: .dpadLeft, width: 30, height: 30, corner: 6).offset(x: -34, y: 0)
            PadButton(gamepad: gamepad, button: .dpadRight, width: 30, height: 30, corner: 6).offset(x: 34, y: 0)
        }
        .frame(width: 100, height: 100)
    }
}

/// The four face buttons in their diamond.
@View
struct FaceButtons {
    let gamepad: Gamepad
    let playStation: Bool

    var body: some View {
        ZStack {
            FaceButton(gamepad: gamepad, button: .y, playStation: playStation).offset(x: 0, y: -38)
            FaceButton(gamepad: gamepad, button: .a, playStation: playStation).offset(x: 0, y: 38)
            FaceButton(gamepad: gamepad, button: .x, playStation: playStation).offset(x: -38, y: 0)
            FaceButton(gamepad: gamepad, button: .b, playStation: playStation).offset(x: 38, y: 0)
        }
        .frame(width: 120, height: 120)
    }
}

/// A face button: its PlayStation symbol, drawn, or its letter.
@View
struct FaceButton {
    let gamepad: Gamepad
    let button: GamepadButton
    let playStation: Bool

    var body: some View {
        let pressed = gamepad.isPressed(button)
        let color = symbolColor
        ZStack {
            Circle().fill(pressed ? color.opacity(0.85) : Theme.idle)
            if playStation {
                symbol(stroke: pressed ? Color.white : color)
            } else {
                Text(gamepad.label(for: button))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(pressed ? Color.white : color)
            }
        }
        .frame(width: 38, height: 38)
    }

    @ViewBuilder
    func symbol(stroke: Color) -> some View {
        switch button {
        case .a:
            CrossGlyph().stroke(stroke, lineWidth: 2.5).frame(width: 16, height: 16)
        case .b:
            Circle().stroke(stroke, lineWidth: 2.5).frame(width: 17, height: 17)
        case .x:
            Rectangle().stroke(stroke, lineWidth: 2.5).frame(width: 15, height: 15)
        default:
            TriangleGlyph().stroke(stroke, lineWidth: 2.5).frame(width: 18, height: 16)
        }
    }

    var symbolColor: Color {
        switch button {
        case .a: Theme.cross
        case .b: Theme.circle
        case .x: Theme.square
        default: Theme.triangle
        }
    }
}

/// A stick: its well, and a dot where the stick is; lit when pressed in.
@View
struct Stick {
    let gamepad: Gamepad
    let left: Bool

    var body: some View {
        let value = left ? gamepad.leftStick : gamepad.rightStick
        let pressed = gamepad.isPressed(left ? .leftThumbstick : .rightThumbstick)
        let reach = 24.0
        ZStack {
            Circle().fill(Color(hex: 0x1E2026))
            Circle().stroke(pressed ? Theme.lit : Theme.padEdge, lineWidth: 2)
            Circle()
                .fill(pressed ? Theme.lit : Theme.idle)
                .frame(width: 34, height: 34)
                // Up is +y on the stick, -y on the screen.
                .offset(x: Double(value.x) * reach, y: -Double(value.y) * reach)
        }
        .frame(width: 84, height: 84)
    }
}

/// ✕, as two strokes.
@View
struct CrossGlyph: Shape {
    func path(in rect: Rect) -> Path {
        var path = Path()
        path.move(to: Point(x: rect.minX, y: rect.minY))
        path.addLine(to: Point(x: rect.maxX, y: rect.maxY))
        path.move(to: Point(x: rect.maxX, y: rect.minY))
        path.addLine(to: Point(x: rect.minX, y: rect.maxY))
        return path
    }
}

/// △.
@View
struct TriangleGlyph: Shape {
    func path(in rect: Rect) -> Path {
        var path = Path()
        path.move(to: Point(x: rect.midX, y: rect.minY))
        path.addLine(to: Point(x: rect.maxX, y: rect.maxY))
        path.addLine(to: Point(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
