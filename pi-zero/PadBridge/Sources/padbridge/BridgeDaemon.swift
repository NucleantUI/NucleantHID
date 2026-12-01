//
//  BridgeDaemon.swift
//  padbridge
//
//  `padbridge run`: one thread, one poll loop. Signals, the bus, the HID
//  listeners, the open channels and the connections being made all wait
//  in the same poll; what happens goes to the bridge, and the bridge's
//  wishes come back here as the `BridgeSystem`.
//

#if os(Linux)
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import CLinuxBluetooth
import PadBridgeCore

final class BridgeDaemon: BridgeSystem {

    typealias Channel = L2CAPChannel

    static let memoryPath = "/var/lib/padbridge/memory"
    /// How often to look for a PS3 controller on USB.
    static let usbScanInterval: UInt64 = 2_000_000

    private let clock = Clock()
    private let signals: Int32
    private let bus: DBusConnection
    private let bluez: BlueZ
    private let listeners: [L2CAPListener]
    private let adapter: BluetoothAddress
    private let usb = SixaxisUSBPairing()

    private var bridge: Bridge<BridgeDaemon>!
    private var channels: [L2CAPChannel] = []
    private var connecting: [L2CAPConnecting] = []
    /// Connections that failed while the bridge was asking for them; told to
    /// it once its call has returned.
    private var failedConnects: [(BluetoothAddress, UInt16)] = []
    private var running = true

    init() throws {
        signals = clb_signal_fd()
        guard signals >= 0 else { throw SystemError("signalfd") }

        bus = try DBusConnection()
        bluez = BlueZ(bus: bus)
        try bluez.setAdapter("Powered", .boolean(true))
        try bluez.setAdapter("Alias", .string(DualShock4.name))
        try bluez.setAdapter("DiscoverableTimeout", .uint32(0))
        try bluez.setAdapter("PairableTimeout", .uint32(0))
        adapter = try bluez.adapterAddress()
        setConnectable()

        try bluez.registerProfile(record: HIDServiceRecord.dualShock4.xml)
        try bluez.registerAgent()
        listeners = [try L2CAPListener(psm: hidControlPSM), try L2CAPListener(psm: hidInterruptPSM)]

        let memory = BridgeMemory(text: readText(Self.memoryPath) ?? "")
        bridge = Bridge(system: self, memory: memory)
        bluez.allowsPairing = { [unowned self] in bridge.isPairing }
        bluez.onPaired = { [unowned self] address in bridge.paired(address) }
        journal("padbridge on \(adapter): a DualShock 4 for \(memory.host.map(String.init(describing:)) ?? "any phone that pairs")")
    }

    func run() throws {
        bridge.start(now: clock.now)
        var nextTick = clock.now
        var nextUSBScan = clock.now

        while running {
            let now = clock.now
            if now >= nextTick {
                nextTick = bridge.tick(now: now)
            }
            if now >= nextUSBScan {
                nextUSBScan = now + Self.usbScanInterval
                for controller in usb.scan(host: adapter) {
                    bridge.controllerPairedOverUSB(controller)
                }
            }

            // Channels the bridge closed itself are done with.
            channels.removeAll(where: \.isClosed)

            var fds: [pollfd] = [
                pollfd(fd: signals, events: Int16(POLLIN), revents: 0),
                pollfd(fd: bus.fd, events: Int16(POLLIN), revents: 0),
            ]
            fds += listeners.map { pollfd(fd: $0.fd, events: Int16(POLLIN), revents: 0) }
            fds += channels.map { pollfd(fd: $0.fd, events: Int16(POLLIN), revents: 0) }
            fds += connecting.map { pollfd(fd: $0.fd, events: Int16(POLLOUT), revents: 0) }

            let wake = min(nextTick, nextUSBScan)
            let timeout = wake > now ? Int32(min((wake - now + 999) / 1000, 1000)) : 0
            if poll(&fds, nfds_t(fds.count), timeout) < 0, errno != EINTR {
                throw SystemError("poll")
            }

            var index = 0
            func next() -> pollfd {
                defer { index += 1 }
                return fds[index]
            }

            if next().revents != 0 {
                handleSignals()
            }
            if next().revents != 0 {
                guard try bus.readAvailable() else { throw SystemError(message: "bluetoothd's bus went away") }
            }
            for message in bus.takeMessages() {
                bluez.handle(message)
            }

            let now2 = clock.now
            for listener in listeners where next().revents != 0 {
                while let channel = listener.accept() {
                    channels.append(channel)
                    bridge.channelOpened(channel, address: channel.address, psm: channel.psm, now: now2)
                }
            }

            for channel in channels {
                let ready = next().revents
                guard ready != 0, !channel.isClosed else { continue }
                // Everything waiting, then whether it hung up.
                var hungUp = ready & Int16(POLLHUP | POLLERR) != 0
                while !channel.isClosed {
                    guard let bytes = channel.receive() else {
                        hungUp = true
                        break
                    }
                    if bytes.isEmpty { break }
                    bridge.received(bytes, on: channel, now: now2)
                }
                if hungUp, !channel.isClosed {
                    channel.close()
                    bridge.channelClosed(channel, now: now2)
                }
            }

            let pending = connecting
            connecting = []
            for attempt in pending {
                guard next().revents != 0 else {
                    connecting.append(attempt)
                    continue
                }
                if let channel = attempt.finish() {
                    channels.append(channel)
                    bridge.channelOpened(channel, address: channel.address, psm: channel.psm, now: now2)
                } else {
                    bridge.connectFailed(to: attempt.address, psm: attempt.psm, now: now2)
                }
            }

            let failures = failedConnects
            failedConnects = []
            for (address, psm) in failures {
                bridge.connectFailed(to: address, psm: psm, now: now2)
            }

            // A phone that just connected wants its reports from now on.
            if bridge.hasHost {
                nextTick = min(nextTick, now2 + Bridge<BridgeDaemon>.reportInterval)
            }
        }

        for channel in channels {
            channel.close()
        }
        journal("padbridge stopped")
    }

    private func handleSignals() {
        while true {
            let signal = clb_read_signal(signals)
            if signal == 0 { return }
            switch signal {
            case SIGUSR1:
                bridge.requestPairingMode(now: clock.now)
            default:
                running = false
            }
        }
    }

    /// `padbridge pair`: tell the running service to start pairing mode.
    static func requestPairingMode() throws {
        guard runCommand(["systemctl", "kill", "--signal=SIGUSR1", "padbridge.service"]) == 0 else {
            throw SystemError(message: "padbridge.service isn't running")
        }
        journal("pairing mode: pair \"\(DualShock4.name)\" on the phone within two minutes")
    }

    // MARK: - BridgeSystem

    func isPaired(_ address: BluetoothAddress) -> Bool {
        bluez.isPaired(address)
    }

    func trust(_ address: BluetoothAddress) {
        bluez.trust(address)
    }

    func forget(_ address: BluetoothAddress) {
        bluez.remove(address)
    }

    /// Pairing mode: findable, and pairable — only then, so nothing pairs
    /// with the controller unasked.
    func setDiscoverable(_ discoverable: Bool) {
        do {
            try bluez.setAdapter("Pairable", .boolean(discoverable))
            try bluez.setAdapter("Discoverable", .boolean(discoverable))
        } catch {
            journal("discoverable \(discoverable): \(error)")
        }
    }

    func connect(to address: BluetoothAddress, psm: UInt16) {
        if let attempt = L2CAPConnecting.start(to: address, psm: psm) {
            connecting.append(attempt)
        } else {
            failedConnects.append((address, psm))
        }
    }

    func save(_ memory: BridgeMemory) {
        makeDirectories("/var/lib/padbridge")
        do {
            try writeFile(Self.memoryPath, memory.text)
        } catch {
            journal("save: \(error)")
        }
    }

    func log(_ message: String) {
        journal(message)
    }
}
#endif
