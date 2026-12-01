//
//  GamepadSystem+Wasm.swift
//  NucleantHID
//
//  The browser: the Gamepad API, through JavaScriptKit. A browser reports
//  a controller only once a button is pressed on it with the page showing
//  (`gamepadconnected`), and tells nothing as it is used: its state is read
//  from `navigator.getGamepads()` every frame of the display while one is
//  connected, so a game reads it as current as on the other platforms.
//
//  Every controller is read in the standard layout the browsers map those
//  they know to (`StandardGamepad`); one the browser doesn't know comes in
//  a layout of its own, and is read as if it were standard. Rumble goes
//  through its `vibrationActuator` where the browser has one. A browser
//  can't set a controller's player or light, or read its battery or motion.
//

#if os(WASI)
import JavaScriptKit
import NucleantUI

/// A controller the browser reports: its place among the Gamepad API's.
final class BrowserGamepad {
    /// Its `index`, the same for as long as it is connected.
    let index: Int

    init(index: Int) {
        self.index = index
    }
}

final class GamepadSystem: GamepadSystemPlatform {

    typealias NativeGamepad = BrowserGamepad

    /// Owns this system.
    private unowned let manager: GamepadManager

    /// The controllers connected, by their index.
    private var connected: [Int: BrowserGamepad] = [:]

    private var onConnection: JSClosure?
    private var onFrame: JSClosure?
    /// Whether the next frame is asked for, to read the controllers in.
    private var frameRequested = false

    init(manager: GamepadManager) {
        self.manager = manager
        // A browser without the Gamepad API has no controllers to report.
        guard JSObject.global.navigator.getGamepads.function != nil else { return }
        let onConnection = JSClosure { [weak self] _ in
            self?.read()
            return .undefined
        }
        self.onConnection = onConnection
        _ = JSObject.global.addEventListener!("gamepadconnected", onConnection)
        _ = JSObject.global.addEventListener!("gamepaddisconnected", onConnection)
        onFrame = JSClosure { [weak self] _ in
            guard let self else { return .undefined }
            frameRequested = false
            read()
            return .undefined
        }
        read()
    }

    deinit {
        if let onConnection {
            _ = JSObject.global.removeEventListener!("gamepadconnected", onConnection)
            _ = JSObject.global.removeEventListener!("gamepaddisconnected", onConnection)
        }
    }

    // MARK: - Reading

    /// Every controller's state, read now: a new one connected, one gone
    /// let go. While one is connected, the next frame reads them again.
    private func read() {
        guard let list = JSObject.global.navigator.getGamepads().object else { return }
        var present: Set<Int> = []
        for slot in 0..<Int(list["length"].number ?? 0) {
            guard let pad = list[slot].object, pad["connected"].boolean != false else { continue }
            let index = Int(pad["index"].number ?? Double(slot))
            present.insert(index)
            let gamepad = connected[index].flatMap { manager.gamepad(for: $0) } ?? connect(pad, index: index)
            read(pad, into: gamepad)
        }
        for (index, native) in connected where !present.contains(index) {
            connected[index] = nil
            manager.disconnected(native)
        }
        if !connected.isEmpty, !frameRequested, let onFrame {
            frameRequested = true
            _ = JSObject.global.requestAnimationFrame!(onFrame)
        }
    }

    private func connect(_ pad: JSObject, index: Int) -> Gamepad {
        let native = BrowserGamepad(index: index)
        connected[index] = native
        let standard = StandardGamepad(id: pad["id"].string ?? "")
        let gamepad = manager.connected(native, name: standard.name, category: standard.category)
        let count = Int(pad["buttons"].object?["length"].number ?? 0)
        gamepad.describe(
            buttons: StandardGamepad.buttons.prefix(count).sorted { $0.rawValue < $1.rawValue },
            light: nil,
            hasRumble: pad["vibrationActuator"].object != nil,
            hasMotion: false,
            playerIndex: nil
        )
        return gamepad
    }

    /// The controller's state into the gamepad.
    private func read(_ pad: JSObject, into gamepad: Gamepad) {
        let buttons = pad["buttons"].object
        let axes = pad["axes"].object
        var pressed: Set<GamepadButton> = []
        var triggers = SIMD2<Float>.zero
        let count = min(Int(buttons?["length"].number ?? 0), StandardGamepad.buttons.count)
        for slot in 0..<count {
            guard let button = buttons?[slot].object else { continue }
            let name = StandardGamepad.buttons[slot]
            if button["pressed"].boolean == true { pressed.insert(name) }
            if name == .leftTrigger { triggers.x = Float(button["value"].number ?? 0) }
            if name == .rightTrigger { triggers.y = Float(button["value"].number ?? 0) }
        }
        func axis(_ slot: Int) -> Double {
            axes?[slot].number ?? 0
        }
        gamepad.update(
            pressed: pressed,
            leftStick: StandardGamepad.stick(x: axis(0), y: axis(1)),
            rightStick: StandardGamepad.stick(x: axis(2), y: axis(3)),
            leftTrigger: triggers.x,
            rightTrigger: triggers.y
        )
    }

    // MARK: - Telling the controller

    /// A browser can't show a controller its player: the gamepad only keeps
    /// it.
    func setPlayerIndex(_ index: Int?, of gamepad: Gamepad) {}

    /// No gamepad here has a light (`hasLight` is false), so this is never
    /// asked.
    func setLight(_ color: Color, of gamepad: Gamepad) {}

    func rumble(_ gamepad: Gamepad, intensity: Float, duration: Duration) {
        guard let list = JSObject.global.navigator.getGamepads().object,
              let actuator = list[gamepad.native.index].object?["vibrationActuator"].object
        else { return }
        guard intensity > 0 else {
            _ = actuator.reset?()
            return
        }
        let effect = JSObject.global.Object.function!.new()
        effect["duration"] = .number(Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15)
        effect["strongMagnitude"] = .number(Double(intensity))
        effect["weakMagnitude"] = .number(Double(intensity))
        _ = actuator.playEffect?("dual-rumble", effect)
    }

    /// No gamepad here has motion (`hasMotion` is false), so this is never
    /// asked.
    func setMotionActive(_ active: Bool, of gamepad: Gamepad) {}
}
#endif
