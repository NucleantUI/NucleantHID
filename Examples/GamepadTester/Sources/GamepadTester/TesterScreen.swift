//
//  TesterScreen.swift
//  GamepadTester
//
//  The controllers down the side, the chosen one drawn and controlled on
//  the right, and its presses logged below. With none connected, how to
//  connect one.
//

import NucleantHID
import NucleantUI

@View
struct TesterScreen {
    @Environment(\.gamepadManager) private var gamepads
    @State private var log = InputLog()
    @State private var chosenID: Gamepad.ID?

    var body: some View {
        let shown = chosen
        HStack(spacing: 0) {
            ControllerList(gamepads: gamepads.gamepads, chosen: shown?.id) { chosenID = $0 }
                .frame(width: 250)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Color(white: 0.5).opacity(0.06))
            Divider()
            if let shown {
                ControllerScreen(gamepad: shown, log: log)
            } else {
                NoController()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { log.listen(to: gamepads) }
    }

    /// The controller chosen, or the one used last.
    var chosen: Gamepad? {
        gamepads.gamepads.first { $0.id == chosenID } ?? gamepads.current ?? gamepads.gamepads.first
    }
}

@View
struct ControllerList {
    let gamepads: [Gamepad]
    let chosen: Gamepad.ID?
    let choose: (Gamepad.ID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("CONTROLLERS")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 8)
            if gamepads.isEmpty {
                Text("None connected")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 18)
            }
            ForEach(gamepads) { gamepad in
                ControllerRow(gamepad: gamepad, isChosen: gamepad.id == chosen) { choose(gamepad.id) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@View
struct ControllerRow {
    let gamepad: Gamepad
    let isChosen: Bool
    let choose: () -> Void
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(gamepad.name)
                .font(.system(size: 13, weight: isChosen ? .semibold : .regular))
                .lineLimit(1)
            HStack(spacing: 6) {
                Text(gamepad.category)
                Text(gamepad.batteryPercent)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isChosen ? AnyShapeStyle(Theme.accent.opacity(0.18)) : (isHovered ? AnyShapeStyle(.fill) : AnyShapeStyle(.clear)))
        )
        .padding(.horizontal, 8)
        .onHover { isHovered = $0 }
        .onTapGesture { choose() }
    }
}

/// How to get a controller to show up.
@View
struct NoController {
    var body: some View {
        VStack(spacing: 10) {
            Text("No controller connected")
                .font(.title3)
            Text("Pair one in System Settings › Bluetooth — a DualShock 4 or DualSense, an Xbox or MFi controller — or plug it in with a cable. The Pi pad bridge pairs as \u{201C}Wireless Controller\u{201D}.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The chosen controller: what it is, its drawing, its controls, its log.
@View
struct ControllerScreen {
    let gamepad: Gamepad
    let log: InputLog

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ControllerHeader(gamepad: gamepad)
                PadDrawing(gamepad: gamepad)
                    .frame(maxWidth: .infinity)
                AxisReadout(gamepad: gamepad)
                ControlsPanel(gamepad: gamepad)
                LogPanel(log: log)
            }
            .padding(24)
        }
    }
}

@View
struct ControllerHeader {
    let gamepad: Gamepad

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(gamepad.name)
                .font(.title2)
                .lineLimit(1)
            Text("\(gamepad.kind == nil ? gamepad.category : "\(gamepad.category) layout")  ·  \(gamepad.batteryDescription)")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension Gamepad {
    /// The battery's charge, "70%"; empty when it doesn't say.
    var batteryPercent: String {
        guard let batteryLevel else { return "" }
        return "\(Int((batteryLevel * 100).rounded()))%"
    }

    /// The battery in words: "Battery 70%, charging".
    var batteryDescription: String {
        guard batteryLevel != nil else { return "Battery unknown" }
        switch batteryState {
        case .charging: return "Battery \(batteryPercent), charging"
        case .full: return "Battery \(batteryPercent), full"
        case .discharging, .unknown: return "Battery \(batteryPercent)"
        }
    }
}
