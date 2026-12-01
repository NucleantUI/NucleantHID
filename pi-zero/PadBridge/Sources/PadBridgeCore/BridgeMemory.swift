//
//  BridgeMemory.swift
//  PadBridge
//

/// What the bridge remembers across restarts: the phone it is a controller
/// for, and the PS3 controllers paired with it over USB.
///
/// Kept as plain lines — `host AA:BB:…`, `controller CC:DD:…` — in
/// /var/lib/padbridge/memory.
public struct BridgeMemory: Equatable, Sendable {

    public var host: BluetoothAddress?
    public var controllers: Set<BluetoothAddress> = []

    public init(host: BluetoothAddress? = nil, controllers: Set<BluetoothAddress> = []) {
        self.host = host
        self.controllers = controllers
    }

    /// Read from its lines; lines it doesn't know are skipped.
    public init(text: String) {
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count == 2, let address = BluetoothAddress(parts[1]) else { continue }
            switch parts[0] {
            case "host": host = address
            case "controller": controllers.insert(address)
            default: break
            }
        }
    }

    public var text: String {
        var lines: [String] = []
        if let host { lines.append("host \(host)") }
        lines += controllers.map { "controller \($0)" }.sorted()
        return lines.map { $0 + "\n" }.joined()
    }
}
