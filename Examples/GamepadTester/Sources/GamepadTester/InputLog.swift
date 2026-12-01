//
//  InputLog.swift
//  GamepadTester
//
//  Every press and release, newest first: heard through the manager's
//  button observers, as a game engine hears them.
//

import NucleantHID
import NucleantUI
import Observation

@MainActor
@Observable
final class InputLog {

    struct Entry: Identifiable {
        let id: Int
        /// Seconds since the log started.
        let time: Double
        let gamepad: String
        let button: String
        let isPressed: Bool
    }

    static let capacity = 60

    private(set) var entries: [Entry] = []
    private(set) var pressCount = 0

    @ObservationIgnored private var nextID = 0
    @ObservationIgnored private let start = ContinuousClock.now
    @ObservationIgnored private var isListening = false

    /// Start hearing `manager`'s gamepads; once.
    func listen(to manager: GamepadManager) {
        guard !isListening else { return }
        isListening = true
        manager.observeButtons { [weak self] gamepad, button, isPressed in
            guard let self else { return false }
            MainActor.assumeIsolated {
                self.add(gamepad: gamepad.name, button: gamepad.label(for: button), isPressed: isPressed)
            }
            return true
        }
    }

    func clear() {
        entries = []
        pressCount = 0
    }

    private func add(gamepad: String, button: String, isPressed: Bool) {
        let elapsed = start.duration(to: .now).components
        let time = Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
        entries.insert(Entry(id: nextID, time: time, gamepad: gamepad, button: button, isPressed: isPressed), at: 0)
        nextID += 1
        if isPressed { pressCount += 1 }
        if entries.count > Self.capacity {
            entries.removeLast(entries.count - Self.capacity)
        }
    }
}
