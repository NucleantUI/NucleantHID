//
//  ControlsPanel.swift
//  GamepadTester
//
//  The numbers behind the drawing, what the controller can be told —
//  player, light, rumble, motion — and the log of presses.
//

import NucleantHID
import NucleantUI

/// Sticks and triggers as numbers, in fixed widths so nothing jumps.
@View
struct AxisReadout {
    let gamepad: Gamepad

    var body: some View {
        HStack(spacing: 32) {
            Readout(title: "Left stick", value: "\(format(gamepad.leftStick.x)) \(format(gamepad.leftStick.y))")
                .frame(width: 150, alignment: .leading)
            Readout(title: "Right stick", value: "\(format(gamepad.rightStick.x)) \(format(gamepad.rightStick.y))")
                .frame(width: 150, alignment: .leading)
            Readout(title: "Triggers", value: "\(format(gamepad.leftTrigger)) \(format(gamepad.rightTrigger))")
                .frame(width: 150, alignment: .leading)
        }
    }
}

@View
struct Readout {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 14, design: .monospaced))
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// A value from -1 to 1, always six characters: " 0.50", "-1.00".
func format(_ value: Float) -> String {
    let hundredths = Int((value * 100).rounded())
    let sign = hundredths < 0 ? "-" : " "
    let magnitude = abs(hundredths)
    let fraction = magnitude % 100
    return "\(sign)\(magnitude / 100).\(fraction < 10 ? "0" : "")\(fraction)"
}

/// Player, light, rumble and motion: what this controller has of them.
@View
struct ControlsPanel {
    @Bindable var gamepad: Gamepad

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ControlRow(title: "Player") {
                Chip(title: "None", isChosen: gamepad.playerIndex == nil) { gamepad.playerIndex = nil }
                ForEach(0..<4, id: \.self) { index in
                    Chip(title: "\(index + 1)", isChosen: gamepad.playerIndex == index) { gamepad.playerIndex = index }
                }
            }
            if gamepad.hasLight {
                ControlRow(title: "Light") {
                    ForEach(Self.lights, id: \.name) { light in
                        Swatch(color: light.color, isChosen: gamepad.light == light.color) { gamepad.light = light.color }
                    }
                }
            }
            if gamepad.hasRumble {
                ControlRow(title: "Rumble") {
                    Chip(title: "Soft", isChosen: false) { gamepad.rumble(0.3, for: .seconds(1)) }
                    Chip(title: "Strong", isChosen: false) { gamepad.rumble(1, for: .seconds(1)) }
                    Chip(title: "Stop", isChosen: false) { gamepad.rumble(0) }
                }
            }
            if gamepad.hasMotion {
                ControlRow(title: "Motion") {
                    Toggle("Sensors on", isOn: $gamepad.isMotionActive)
                    MotionReadout(gamepad: gamepad)
                }
            }
        }
    }

    static let lights: [(name: String, color: Color)] = [
        ("blue", Color(red: 0, green: 0, blue: 1)),
        ("red", Color(red: 1, green: 0, blue: 0)),
        ("green", Color(red: 0, green: 1, blue: 0)),
        ("pink", Color(red: 1, green: 0, blue: 0.6)),
        ("white", Color(red: 1, green: 1, blue: 1)),
    ]
}

@View
struct ControlRow<Content: View> {
    let title: String
    let content: Content

    init(title: String, _viewID: ViewID = #viewID, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
        self._viewID = _viewID
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 70, alignment: .leading)
            content
        }
    }
}

@View
struct Chip {
    let title: String
    let isChosen: Bool
    let action: () -> Void

    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: isChosen ? .semibold : .regular))
            .foregroundStyle(isChosen ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
            .padding(horizontal: 12, vertical: 5)
            .background(Capsule().fill(isChosen ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.fill)))
            .onTapGesture { action() }
    }
}

@View
struct Swatch {
    let color: Color
    let isChosen: Bool
    let action: () -> Void

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 22, height: 22)
            .overlay(Circle().stroke(isChosen ? AnyShapeStyle(.primary) : AnyShapeStyle(Color(white: 0.5).opacity(0.4)), lineWidth: isChosen ? 2 : 1))
            .onTapGesture { action() }
    }
}

@View
struct MotionReadout {
    let gamepad: Gamepad

    var body: some View {
        HStack(spacing: 16) {
            Readout(title: "Gravity", value: vector(gamepad.gravity))
                .frame(width: 220, alignment: .leading)
            Readout(title: "Rotation (rad/s)", value: vector(gamepad.rotationRate))
                .frame(width: 220, alignment: .leading)
        }
    }

    func vector(_ value: SIMD3<Float>) -> String {
        "\(format(value.x)) \(format(value.y)) \(format(value.z))"
    }
}

/// The presses, newest first, as the button observers heard them.
@View
struct LogPanel {
    let log: InputLog

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Input log")
                    .font(.headline)
                Text("\(log.pressCount) presses")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(width: 110, alignment: .leading)
                Spacer()
                Chip(title: "Clear", isChosen: false) { log.clear() }
            }
            if log.entries.isEmpty {
                Text("Press a button.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(log.entries.prefix(14))) { entry in
                    HStack(spacing: 14) {
                        Text(seconds(entry.time))
                            .frame(width: 80, alignment: .trailing)
                        Text(entry.button)
                            .frame(width: 90, alignment: .leading)
                        Text(entry.isPressed ? "down" : "up")
                            .foregroundStyle(entry.isPressed ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary))
                            .frame(width: 44, alignment: .leading)
                        Text(entry.gamepad)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .font(.system(size: 12, design: .monospaced))
                }
            }
        }
    }

    /// "12.345 s".
    func seconds(_ value: Double) -> String {
        let milliseconds = Int((value * 1000).rounded())
        let fraction = milliseconds % 1000
        let padding = fraction < 10 ? "00" : (fraction < 100 ? "0" : "")
        return "\(milliseconds / 1000).\(padding)\(fraction) s"
    }
}
