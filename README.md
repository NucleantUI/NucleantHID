# NucleantHID

Gamepads and other input devices for [NucleantUI](https://github.com/NucleantUI/NucleantUI) apps — and for the game engine behind them.

```swift
import NucleantHID
import NucleantUI

@View
struct Player {
    @Environment(\.gamepadManager) private var gamepads

    var body: some View {
        if let pad = gamepads.current {
            Text(pad.isPressed(.a) ? "Jump!" : "…")
            Circle()
                .frame(width: 20, height: 20)
                .offset(x: Double(pad.leftStick.x) * 100, y: -Double(pad.leftStick.y) * 100)
        }
    }
}
```

## Gamepads

`@Environment(\.gamepadManager)` is a `GamepadManager`: every controller connected, as a `Gamepad`, and the one used last as `current`. Both are `@Observable`: a view rebuilds for what it read — the list for a new controller, one stick for that stick.

A `Gamepad` has:

- **Input**: `pressedButtons` / `isPressed(_:)`, `leftStick` and `rightStick` (-1…1, up is +y), `leftTrigger` and `rightTrigger` (0…1). Buttons are named by position — `.a` is the bottom face button: Cross on a PlayStation controller, A on an Xbox one — and `label(for:)` gives the controller's own name for one.
- **What it is**: `name`, `category` and `kind` (`.dualShock4`, `.dualSense`, `.xboxOne`, `.mfi` …), `buttons` it has.
- **Battery**: `batteryLevel`, `batteryState`.
- **Output**: `playerIndex`, `light` (a DualShock 4's light bar), `rumble(_:for:)`.
- **Motion**: `isMotionActive`, `gravity`, `rotationRate`.

### Into a game engine

A game loop reads the gamepad every frame; its state is always current. To hear each press as it happens instead:

```swift
gamepads.observeButtons { gamepad, button, isPressed in
    engine.send(button, down: isPressed, player: gamepad.playerIndex ?? 0)
    return true  // false stops
}
```

## Platforms

- **macOS, iOS and iPadOS**: GameController. Every controller the system knows, with its battery, player, light, rumble and motion.
  - On the Mac, a PS3 controller plugged in over USB works too, as a DualShock 3. GameController lists it but leaves it silent, so NucleantHID opens it itself to start it, show its player on its lights and read the Select and PS buttons GameController leaves out. If it has been plugged in a while, press PS once.
- **The browser** (WebAssembly): the Gamepad API. A browser reports a controller once a button is pressed on it with the page showing, then reads it every frame, in the standard layout browsers map the controllers they know to. Rumble works where the browser has it; a browser can't set a controller's player or light, or read its battery or motion.

The other platforms come one at a time.

## The Pi Zero game controller

[`pi-zero/`](pi-zero/) turns a Raspberry Pi Zero 2 W into a game controller for iPhone, iPad and Mac: a PS3 controller connects to the Pi, and the Pi shows itself to the device as a DualShock 4. NucleantHID reads it like any other controller.

## Example

[`Examples/GamepadTester`](Examples/GamepadTester/): every controller connected, drawn live, with its battery, player, light, rumble, motion and a log of each press.

```sh
cd Examples/GamepadTester
swift run GamepadTester
```
