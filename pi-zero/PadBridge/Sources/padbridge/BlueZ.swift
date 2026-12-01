//
//  BlueZ.swift
//  padbridge
//
//  bluetoothd over D-Bus: the adapter's settings, the HID service record,
//  the pairing agent, and what is known about devices.
//

#if os(Linux)
import PadBridgeCore

final class BlueZ {

    private let bus: DBusConnection
    let adapterPath = "/org/bluez/hci0"
    static let profilePath = "/org/nucleant/padbridge/hid"
    static let agentPath = "/org/nucleant/padbridge/agent"
    static let hidUUID = "00001124-0000-1000-8000-00805f9b34fb"

    /// Whether the agent lets a phone pair now: pairing mode.
    var allowsPairing: () -> Bool = { false }
    /// A phone paired through the agent.
    var onPaired: (BluetoothAddress) -> Void = { _ in }

    init(bus: DBusConnection) {
        self.bus = bus
    }

    // MARK: - The adapter

    func adapterAddress() throws -> BluetoothAddress {
        let reply = try bus.call(properties(path: adapterPath, "Get", [.string("org.bluez.Adapter1"), .string("Address")]))
        guard let text = reply.body.first?.stringValue, let address = BluetoothAddress(text) else {
            throw SystemError(message: "the adapter has no address")
        }
        return address
    }

    func setAdapter(_ property: String, _ value: DBusValue) throws {
        _ = try bus.call(properties(path: adapterPath, "Set", [.string("org.bluez.Adapter1"), .string(property), .variant(value)]))
    }

    // MARK: - Registering

    /// Publish the HID service record. bluetoothd only serves it: the
    /// bridge listens on the HID channels itself.
    func registerProfile(record: String) throws {
        _ = try bus.call(.methodCall(
            destination: "org.bluez", path: "/org/bluez", interface: "org.bluez.ProfileManager1", member: "RegisterProfile",
            body: [
                .objectPath(Self.profilePath),
                .string(Self.hidUUID),
                .properties([
                    ("ServiceRecord", .string(record)),
                    ("Role", .string("server")),
                    ("RequireAuthentication", .boolean(false)),
                    ("RequireAuthorization", .boolean(false)),
                ]),
            ]
        ))
    }

    /// Be the agent bluetoothd asks about pairing: a controller has no
    /// screen or keys, so pairing is "just works" — while pairing mode is on.
    func registerAgent() throws {
        _ = try bus.call(.methodCall(
            destination: "org.bluez", path: "/org/bluez", interface: "org.bluez.AgentManager1", member: "RegisterAgent",
            body: [.objectPath(Self.agentPath), .string("NoInputNoOutput")]
        ))
        _ = try bus.call(.methodCall(
            destination: "org.bluez", path: "/org/bluez", interface: "org.bluez.AgentManager1", member: "RequestDefaultAgent",
            body: [.objectPath(Self.agentPath)]
        ))
    }

    // MARK: - Devices

    func isPaired(_ address: BluetoothAddress) -> Bool {
        let reply = try? bus.call(properties(path: devicePath(address), "Get", [.string("org.bluez.Device1"), .string("Paired")]))
        return reply?.body.first?.boolValue ?? false
    }

    func trust(_ address: BluetoothAddress) {
        do {
            _ = try bus.call(properties(path: devicePath(address), "Set", [.string("org.bluez.Device1"), .string("Trusted"), .variant(.boolean(true))]))
        } catch {
            journal("trust \(address): \(error)")
        }
    }

    func remove(_ address: BluetoothAddress) {
        do {
            _ = try bus.call(.methodCall(
                destination: "org.bluez", path: adapterPath, interface: "org.bluez.Adapter1", member: "RemoveDevice",
                body: [.objectPath(devicePath(address))]
            ))
        } catch {
            journal("remove \(address): \(error)")
        }
    }

    private func devicePath(_ address: BluetoothAddress) -> String {
        adapterPath + "/" + address.bluezNode
    }

    private func properties(path: String, _ member: String, _ body: [DBusValue]) -> DBusMessage {
        .methodCall(destination: "org.bluez", path: path, interface: "org.freedesktop.DBus.Properties", member: member, body: body)
    }

    // MARK: - Calls from bluetoothd

    /// Answer a call bluetoothd made to the agent or the profile.
    func handle(_ message: DBusMessage) {
        guard message.kind == .methodCall else { return }
        let reply: DBusMessage
        switch (message.path, message.interface, message.member) {
        case (Self.agentPath, "org.bluez.Agent1", let member?):
            reply = agent(member, message)
        case (Self.profilePath, "org.bluez.Profile1", "NewConnection"):
            // The bridge takes its channels itself.
            reply = message.errorReply("org.bluez.Error.NotSupported", "padbridge listens on the HID channels itself")
        case (Self.profilePath, "org.bluez.Profile1", _):
            reply = message.reply()
        default:
            reply = message.errorReply("org.freedesktop.DBus.Error.UnknownMethod", "unknown method")
        }
        if message.flags & 0x01 == 0 {
            _ = try? bus.send(reply)
        }
    }

    private func agent(_ member: String, _ message: DBusMessage) -> DBusMessage {
        let device = message.body.first?.stringValue.flatMap { path -> BluetoothAddress? in
            guard let node = path.split(separator: "/").last, node.hasPrefix("dev_") else { return nil }
            return BluetoothAddress(node.dropFirst(4).replacingUnderscores)
        }
        let rejected = message.errorReply("org.bluez.Error.Rejected", "not in pairing mode")
        switch member {
        case "RequestConfirmation", "RequestAuthorization":
            guard allowsPairing() else {
                journal("pairing refused: not in pairing mode")
                return rejected
            }
            if let device {
                journal("\(device): pairing")
                onPaired(device)
            }
            return message.reply()
        case "RequestPinCode":
            guard allowsPairing() else { return rejected }
            if let device { onPaired(device) }
            return message.reply([.string("0000")])
        case "RequestPasskey":
            guard allowsPairing() else { return rejected }
            if let device { onPaired(device) }
            return message.reply([.uint32(0)])
        default:
            // AuthorizeService (only for paired devices), DisplayPinCode,
            // DisplayPasskey, Cancel, Release.
            return message.reply()
        }
    }
}

private extension Substring {
    /// `AA_BB_CC_DD_EE_FF` as `AA:BB:CC:DD:EE:FF`.
    var replacingUnderscores: String {
        String(map { $0 == "_" ? ":" : $0 })
    }
}
#endif
