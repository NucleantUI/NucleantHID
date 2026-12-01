//
//  BlueZSetup.swift
//  PadBridge
//
//  What `padbridge install` writes, as text: BlueZ's settings for looking
//  like a DualShock 4, the change to how bluetoothd starts, and the
//  service that runs the bridge.
//

/// BlueZ's /etc/bluetooth/main.conf, changed a key at a time; the rest —
/// comments included — stays as it was.
public struct BlueZMainConf: Sendable {

    public private(set) var lines: [String]

    public init(_ text: String) {
        lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if lines.last == "" { lines.removeLast() }
    }

    public var text: String {
        lines.joined(separator: "\n") + "\n"
    }

    /// The value `key` has in `section`, if it is set.
    public func value(_ key: String, in section: String) -> String? {
        guard let range = range(of: section) else { return nil }
        for line in lines[range] {
            if let (name, value) = setting(line), name == key { return value }
        }
        return nil
    }

    /// Set `key` in `section`: where it is already set, else where the file
    /// has it commented out, else at the end of the section — which is added
    /// when missing.
    public mutating func set(_ key: String, _ value: String, in section: String) {
        let line = "\(key) = \(value)"
        guard let range = range(of: section) else {
            if lines.last.map({ !$0.isEmpty }) ?? false { lines.append("") }
            lines += ["[\(section)]", line]
            return
        }
        if let index = range.first(where: { setting(lines[$0])?.key == key }) {
            lines[index] = line
        } else if let index = range.first(where: { commentedSetting(lines[$0]) == key }) {
            lines[index] = line
        } else {
            // After the section's last line that isn't blank.
            let last = range.last(where: { !lines[$0].trimmingSpaces.isEmpty }) ?? range.lowerBound - 1
            lines.insert(line, at: last + 1)
        }
    }

    /// The settings that make the Pi a DualShock 4 to whoever looks: its
    /// name, its class (peripheral, gamepad), its Device ID record (Sony,
    /// DualShock 4); discoverable and pairable for as long as the bridge
    /// says; Bluetooth Classic only; quick to accept the PS3 controller
    /// connecting; and on at boot.
    public mutating func applyBridgeSettings() {
        set("Name", DualShock4.name, in: "General")
        set("Class", "0x002508", in: "General")
        func hex(_ value: UInt16) -> String { hexString([UInt8(value >> 8), UInt8(value & 0xFF)]) }
        let deviceID = "usb:\(hex(DualShock4.vendorID)):\(hex(DualShock4.productID)):\(hex(DualShock4.version))"
        set("DeviceID", deviceID, in: "General")
        set("DiscoverableTimeout", "0", in: "General")
        set("PairableTimeout", "0", in: "General")
        set("ControllerMode", "bredr", in: "General")
        set("FastConnectable", "true", in: "General")
        set("JustWorksRepairing", "always", in: "General")
        set("AutoEnable", "true", in: "Policy")
    }

    /// The lines of `section`, its header excluded.
    private func range(of section: String) -> Range<Int>? {
        guard let header = lines.firstIndex(where: { $0.trimmingSpaces == "[\(section)]" }) else { return nil }
        let end = lines[(header + 1)...].firstIndex(where: { $0.trimmingSpaces.hasPrefix("[") }) ?? lines.count
        return (header + 1)..<end
    }

    private func setting(_ line: String) -> (key: String, value: String)? {
        let trimmed = line.trimmingSpaces
        guard !trimmed.hasPrefix("#"), !trimmed.hasPrefix(";"), let equals = trimmed.firstIndex(of: "=") else {
            return nil
        }
        return (String(trimmed[..<equals]).trimmingSpaces, String(trimmed[trimmed.index(after: equals)...]).trimmingSpaces)
    }

    private func commentedSetting(_ line: String) -> String? {
        let trimmed = line.trimmingSpaces
        guard trimmed.hasPrefix("#") else { return nil }
        return setting(String(trimmed.dropFirst()))?.key
    }
}

/// The plugins bluetoothd runs without: `input` would take the HID channels
/// the bridge listens on, `sixaxis` would pair PS3 controllers its own way,
/// and `hostname` would give the Pi its computer's class and name.
public let bluetoothdDisabledPlugins = ["input", "sixaxis", "hostname"]

/// A systemd drop-in for bluetooth.service that starts bluetoothd as its
/// unit does, without the plugins above. `unit` is the text of
/// bluetooth.service; `nil` when it has no ExecStart.
public func bluetoothServiceOverride(unit: String) -> String? {
    guard let line = unit.split(separator: "\n").first(where: { $0.trimmingSpaces.hasPrefix("ExecStart=") }) else {
        return nil
    }
    let command = line.trimmingSpaces.dropFirst("ExecStart=".count)
    var words = command.split(separator: " ").map(String.init)
    var disabled = bluetoothdDisabledPlugins
    words.removeAll { word in
        guard word.hasPrefix("--noplugin=") else { return false }
        for plugin in word.dropFirst("--noplugin=".count).split(separator: ",") where !disabled.contains(String(plugin)) {
            disabled.append(String(plugin))
        }
        return true
    }
    words.append("--noplugin=" + disabled.joined(separator: ","))
    return """
        # Written by padbridge install: bluetoothd without the plugins that
        # would take the PS3 controller and the HID channels from the bridge.
        [Service]
        ExecStart=
        ExecStart=\(words.joined(separator: " "))

        """
}

/// The systemd service that runs the bridge.
public let padbridgeServiceUnit = """
    [Unit]
    Description=Pad bridge: a PS3 controller relayed as a DualShock 4
    After=bluetooth.service
    Requires=bluetooth.service

    [Service]
    ExecStart=/usr/local/bin/padbridge run
    Restart=always
    RestartSec=2

    [Install]
    WantedBy=multi-user.target

    """

extension StringProtocol {
    /// Without spaces and tabs at either end.
    var trimmingSpaces: String {
        var characters = Substring(self)
        while let first = characters.first, first == " " || first == "\t" || first == "\r" { characters.removeFirst() }
        while let last = characters.last, last == " " || last == "\t" || last == "\r" { characters.removeLast() }
        return String(characters)
    }
}
