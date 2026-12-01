//
//  Bridge.swift
//  PadBridge
//
//  The bridge between the two links: the PS3 controller connected to the
//  Pi, and the phone the Pi is a DualShock 4 for. Both come in on the same
//  two L2CAP channels — HID control and interrupt — and the bridge tells
//  them apart: a phone pairs, a PS3 controller never does.
//
//  It runs on one thread. The system around it hands it what happened —
//  a channel opened, bytes came, a channel closed, time passed — and it
//  answers through the channels and the `BridgeSystem`.
//

/// A connection the bridge sends on: an L2CAP channel on the Pi.
public protocol HIDChannel: AnyObject {
    /// Send one message. False when it can't go now — the link is busy —
    /// or the channel is gone; a report that doesn't go is replaced by the
    /// next one.
    @discardableResult
    func send(_ bytes: [UInt8]) -> Bool
    func close()
}

/// What the bridge needs of the system: BlueZ, outgoing connections, a
/// place to keep its memory, a log.
public protocol BridgeSystem: AnyObject {
    associatedtype Channel: HIDChannel

    /// Whether the device at `address` is paired with this one.
    func isPaired(_ address: BluetoothAddress) -> Bool
    /// Trust a paired phone, so it connects without being asked about.
    func trust(_ address: BluetoothAddress)
    /// Forget a phone that unpaired.
    func forget(_ address: BluetoothAddress)
    /// Whether phones can find this controller and pair with it.
    func setDiscoverable(_ discoverable: Bool)
    /// Start connecting to `psm` on `address`. The system answers with
    /// `Bridge.channelOpened` or `Bridge.connectFailed`.
    func connect(to address: BluetoothAddress, psm: UInt16)
    func save(_ memory: BridgeMemory)
    func log(_ message: String)
}

public final class Bridge<System: BridgeSystem> {

    public typealias Channel = System.Channel

    /// How often the phone gets a report while nothing changes.
    public static var reportInterval: UInt64 { 8_000 }
    /// How long pairing mode lasts when asked for.
    public static var pairingDuration: UInt64 { 120_000_000 }
    /// How long PS + Select are held to ask for pairing mode.
    public static var pairingComboDuration: UInt64 { 3_000_000 }
    /// How long to wait between attempts to connect back to the phone.
    public static var reconnectInterval: UInt64 { 10_000_000 }
    /// How long the PS3 controller gets to answer a control message.
    static var controlTimeout: UInt64 { 1_000_000 }

    private unowned let system: System

    public private(set) var memory: BridgeMemory

    /// Until when phones can find and pair with this controller; `.max`
    /// while it has no phone yet, `nil` when not pairing.
    public private(set) var pairingDeadline: UInt64?

    private var controller: ControllerLink<Channel>?
    private var host: HostLink<Channel>?

    /// Devices that paired through the agent this run: phones.
    private var pairingHosts: Set<BluetoothAddress> = []

    /// When PS + Select were pressed together, and whether holding them
    /// already started pairing mode.
    private var comboStart: UInt64?
    private var comboFired = false

    private var nextReconnect: UInt64 = 0

    /// What the phone was last told, for when the controller goes away.
    private var lastPad = PadState()

    /// Times are monotonic microseconds.
    public init(system: System, memory: BridgeMemory) {
        self.system = system
        self.memory = memory
    }

    public var isPairing: Bool { pairingDeadline != nil }
    public var hasController: Bool { controller?.isReady ?? false }
    public var hasHost: Bool { host?.isReady ?? false }

    /// Start: pairing mode until a phone pairs, if none has yet.
    public func start(now: UInt64) {
        if memory.host == nil {
            setPairing(until: .max, now: now)
        } else {
            system.setDiscoverable(false)
        }
    }

    // MARK: - Events

    /// A channel opened: accepted from a device, or one the bridge asked for.
    public func channelOpened(_ channel: Channel, address: BluetoothAddress, psm: UInt16, now: UInt64) {
        guard psm == hidControlPSM || psm == hidInterruptPSM else {
            channel.close()
            return
        }

        if let controller, controller.address == address {
            attach(channel, psm: psm, to: controller, now: now)
            return
        }
        if let host, host.address == address {
            attach(channel, psm: psm, to: host, now: now)
            return
        }

        if isController(address) {
            guard controller == nil else {
                system.log("\(address): a second controller, refused")
                channel.close()
                return
            }
            system.log("\(address): PS3 controller connecting")
            let link = ControllerLink<Channel>(address: address)
            controller = link
            attach(channel, psm: psm, to: link, now: now)
        } else {
            if let host {
                guard !host.isReady else {
                    system.log("\(address): a second phone, refused")
                    channel.close()
                    return
                }
                host.close()
            }
            system.log("\(address): phone connecting")
            let link = HostLink<Channel>(address: address, outgoing: false)
            host = link
            attach(channel, psm: psm, to: link, now: now)
        }
    }

    /// Bytes came in on `channel`.
    public func received(_ bytes: [UInt8], on channel: Channel, now: UInt64) {
        guard let message = HIDPMessage(bytes) else { return }
        if let controller, channel === controller.control {
            controllerControl(message, controller, now: now)
        } else if let controller, channel === controller.interrupt {
            controllerInterrupt(message, controller, now: now)
        } else if let host, channel === host.control {
            hostControl(message, host, now: now)
        } else if let host, channel === host.interrupt {
            if case .data(.output, let report) = message {
                hostOutput(report, host, now: now)
            }
        }
    }

    /// `channel` closed: the device went away, or the link broke.
    public func channelClosed(_ channel: Channel, now: UInt64) {
        if let controller, channel === controller.control || channel === controller.interrupt {
            system.log("\(controller.address): PS3 controller gone")
            controller.close()
            self.controller = nil
            comboStart = nil
            // Let go of everything on the phone.
            lastPad = lastPad.released
            sendReport(now: now)
        } else if let host, channel === host.control || channel === host.interrupt {
            system.log("\(host.address): phone gone")
            host.close()
            self.host = nil
            nextReconnect = now + Self.reconnectInterval
        }
    }

    /// A connection the bridge asked for didn't come.
    public func connectFailed(to address: BluetoothAddress, psm: UInt16, now: UInt64) {
        guard let host, host.address == address, host.outgoing else { return }
        system.log("\(address): phone not reachable")
        host.close()
        self.host = nil
        nextReconnect = now + Self.reconnectInterval
    }

    /// A device paired through the agent: a phone.
    public func paired(_ address: BluetoothAddress) {
        pairingHosts.insert(address)
    }

    /// A PS3 controller on USB was told to connect here.
    public func controllerPairedOverUSB(_ address: BluetoothAddress) {
        guard !memory.controllers.contains(address) else { return }
        memory.controllers.insert(address)
        system.save(memory)
    }

    /// Phones can find and pair with this controller for a while.
    public func requestPairingMode(now: UInt64) {
        system.log("pairing mode")
        setPairing(until: now + Self.pairingDuration, now: now)
    }

    /// Time passed. Returns when it wants calling next.
    @discardableResult
    public func tick(now: UInt64) -> UInt64 {
        if let host, host.isReady, now >= host.lastSent + Self.reportInterval {
            sendReport(now: now)
        }

        if let controller {
            if let sentAt = controller.awaitingSince, now >= sentAt + Self.controlTimeout {
                controller.awaitingSince = nil
                controller.sendNext(now: now)
            }
            checkPairingCombo(controller.sixaxis.pad, now: now)
        }

        if let deadline = pairingDeadline, deadline != .max, now >= deadline {
            system.log("pairing mode over")
            setPairing(until: nil, now: now)
        }

        reconnectIfNeeded(now: now)

        if host?.isReady == true { return now + Self.reportInterval }
        return now + 100_000
    }

    // MARK: - Links

    /// A device that never paired is a PS3 controller: those connect
    /// without pairing. Anything paired, or remembered as the phone, is a
    /// phone.
    private func isController(_ address: BluetoothAddress) -> Bool {
        if memory.controllers.contains(address) { return true }
        if memory.host == address || pairingHosts.contains(address) { return false }
        return !system.isPaired(address)
    }

    private func attach(_ channel: Channel, psm: UInt16, to link: ControllerLink<Channel>, now: UInt64) {
        if psm == hidControlPSM {
            link.control?.close()
            link.control = channel
        } else {
            link.interrupt?.close()
            link.interrupt = channel
        }
        guard link.isReady, !link.enabled else { return }
        // Start its reports, and light its LED.
        link.enabled = true
        link.queue.append(HIDPMessage.setReport(.feature, report: Sixaxis.enableReports).bytes)
        updateControllerOutput(now: now)
        system.log("\(link.address): PS3 controller connected")
        nextReconnect = now
    }

    private func attach(_ channel: Channel, psm: UInt16, to link: HostLink<Channel>, now: UInt64) {
        if psm == hidControlPSM {
            link.control?.close()
            link.control = channel
            // Connecting back: the interrupt channel follows the control one.
            if link.outgoing, link.interrupt == nil {
                system.connect(to: link.address, psm: hidInterruptPSM)
            }
        } else {
            link.interrupt?.close()
            link.interrupt = channel
        }
        guard link.isReady else { return }

        system.log("\(link.address): phone connected")
        if memory.host != link.address || memory.controllers.contains(link.address) {
            memory.host = link.address
            memory.controllers.remove(link.address)
            system.save(memory)
        }
        system.trust(link.address)
        if isPairing {
            setPairing(until: nil, now: now)
        }
        sendReport(now: now)
    }

    // MARK: - The PS3 controller

    private func controllerControl(_ message: HIDPMessage, _ link: ControllerLink<Channel>, now: UInt64) {
        guard case .handshake(let result) = message else { return }
        if result != .successful {
            system.log("\(link.address): PS3 controller answered \(result)")
        }
        link.awaitingSince = nil
        link.sendNext(now: now)
    }

    private func controllerInterrupt(_ message: HIDPMessage, _ link: ControllerLink<Channel>, now: UInt64) {
        guard case .data(.input, let report) = message, link.sixaxis.read(report) else { return }
        let pad = link.sixaxis.pad
        checkPairingCombo(pad, now: now)
        if pad != lastPad {
            lastPad = pad
            sendReport(now: now)
        }
    }

    /// Holding PS + Select for three seconds starts pairing mode.
    private func checkPairingCombo(_ pad: PadState, now: UInt64) {
        guard pad.buttons.isSuperset(of: [.ps, .share]) else {
            comboStart = nil
            comboFired = false
            return
        }
        let start = comboStart ?? now
        comboStart = start
        if !comboFired, now >= start + Self.pairingComboDuration {
            comboFired = true
            requestPairingMode(now: now)
        }
    }

    /// Send the controller its LEDs and rumble as they are now.
    private func updateControllerOutput(now: UInt64) {
        guard let controller, controller.isReady else { return }
        let leds: UInt8 = isPairing ? 0x0F : playerLEDs(controller.light)
        let report = controller.sixaxis.outputReport(
            leds: leds, strongRumble: controller.strongRumble, weakRumble: controller.weakRumble
        )
        // Only the newest output matters: drop one still waiting.
        let message = HIDPMessage.setReport(.output, report: report).bytes
        controller.queue.removeAll { $0.first == message.first }
        controller.queue.append(message)
        controller.sendNext(now: now)
    }

    /// The PS3 controller's LED for the colour the phone gave the light
    /// bar: the player colours are blue, red, green and pink, in order.
    func playerLEDs(_ light: PadLight?) -> UInt8 {
        guard let light else { return 0x01 }
        let (red, green, blue) = (Int(light.red), Int(light.green), Int(light.blue))
        if red > green, blue > green, blue * 2 >= red, red * 2 >= blue { return 0x08 }
        if blue >= red, blue >= green, blue > 0 { return 0x01 }
        if red >= green, red > 0 { return 0x02 }
        if green > 0 { return 0x04 }
        return 0x01
    }

    // MARK: - The phone

    private func hostControl(_ message: HIDPMessage, _ link: HostLink<Channel>, now: UInt64) {
        switch message {
        case .getReport(.feature, let id?, let size):
            guard var report = link.dualShock4.featureReport(id) else {
                link.control?.send(HIDPMessage.handshake(.invalidReportID).bytes)
                return
            }
            if let size, Int(size) < report.count { report = Array(report.prefix(Int(size))) }
            link.control?.send(HIDPMessage.data(.feature, report: report).bytes)
        case .getReport(.input, _, _):
            let report = link.dualShock4.inputReport(lastPad, timestamp: timestamp(now))
            link.control?.send(HIDPMessage.data(.input, report: report).bytes)
        case .getReport:
            link.control?.send(HIDPMessage.handshake(.invalidReportID).bytes)
        case .setReport(.output, let report):
            hostOutput(report, link, now: now)
            link.control?.send(HIDPMessage.handshake(.successful).bytes)
        case .setReport, .setProtocol:
            link.control?.send(HIDPMessage.handshake(.successful).bytes)
        case .getProtocol:
            // Report protocol.
            link.control?.send(HIDPMessage.data(.other, report: [0x01]).bytes)
        case .data(.output, let report):
            hostOutput(report, link, now: now)
        case .control(HIDControlOperation.virtualCableUnplug.rawValue):
            system.log("\(link.address): phone unpaired")
            if memory.host == link.address {
                memory.host = nil
                system.save(memory)
            }
            system.forget(link.address)
            link.close()
            host = nil
            setPairing(until: .max, now: now)
        case .control, .handshake, .data:
            break
        }
    }

    /// The phone set rumble or the light bar: pass it to the controller.
    private func hostOutput(_ report: [UInt8], _ link: HostLink<Channel>, now: UInt64) {
        guard let feedback = link.dualShock4.feedback(fromOutputReport: report), let controller else { return }
        var changed = false
        if let strong = feedback.strongRumble, strong != controller.strongRumble {
            controller.strongRumble = strong
            changed = true
        }
        if let weak = feedback.weakRumble, weak != controller.weakRumble {
            controller.weakRumble = weak
            changed = true
        }
        if let light = feedback.light, light != controller.light {
            controller.light = light
            changed = true
        }
        if changed {
            updateControllerOutput(now: now)
        }
    }

    private func sendReport(now: UInt64) {
        guard let host, host.isReady, let interrupt = host.interrupt else { return }
        let report = host.dualShock4.inputReport(lastPad, timestamp: timestamp(now))
        interrupt.send(HIDPMessage.data(.input, report: report).bytes)
        host.lastSent = now
    }

    /// The report's sensor clock: 16/3 µs per unit.
    private func timestamp(_ now: UInt64) -> UInt16 {
        UInt16(truncatingIfNeeded: now &* 3 / 16)
    }

    /// With a controller and no phone, connect back to the phone it had.
    private func reconnectIfNeeded(now: UInt64) {
        guard host == nil, hasController, !isPairing, let address = memory.host, now >= nextReconnect else { return }
        nextReconnect = now + Self.reconnectInterval
        system.log("\(address): connecting to the phone")
        host = HostLink<Channel>(address: address, outgoing: true)
        system.connect(to: address, psm: hidControlPSM)
    }

    private func setPairing(until deadline: UInt64?, now: UInt64) {
        let wasPairing = isPairing
        pairingDeadline = deadline
        if wasPairing != isPairing || deadline == .max {
            system.setDiscoverable(isPairing)
        }
        updateControllerOutput(now: now)
    }
}

/// The PS3 controller's channels, and what it is told.
final class ControllerLink<Channel: HIDChannel> {
    let address: BluetoothAddress
    var control: Channel?
    var interrupt: Channel?
    let sixaxis = Sixaxis()

    /// Whether its reports were asked for.
    var enabled = false
    /// Control messages still to send: one at a time, each answered with a
    /// handshake before the next.
    var queue: [[UInt8]] = []
    /// When the message being answered went.
    var awaitingSince: UInt64?
    var lastSent: UInt64 = 0

    var strongRumble: UInt8 = 0
    var weakRumble: UInt8 = 0
    var light: PadLight?

    init(address: BluetoothAddress) {
        self.address = address
    }

    var isReady: Bool { control != nil && interrupt != nil }

    func sendNext(now: UInt64) {
        guard awaitingSince == nil, isReady, let control, !queue.isEmpty else { return }
        let message = queue.removeFirst()
        if control.send(message) {
            awaitingSince = now
            lastSent = now
        }
    }

    func close() {
        control?.close()
        interrupt?.close()
        control = nil
        interrupt = nil
    }
}

/// The phone's channels, and the DualShock 4 it is shown.
final class HostLink<Channel: HIDChannel> {
    let address: BluetoothAddress
    /// Whether the bridge connected to it, rather than it to the bridge.
    let outgoing: Bool
    var control: Channel?
    var interrupt: Channel?
    let dualShock4 = DualShock4()
    var lastSent: UInt64 = 0

    init(address: BluetoothAddress, outgoing: Bool) {
        self.address = address
        self.outgoing = outgoing
    }

    var isReady: Bool { control != nil && interrupt != nil }

    func close() {
        control?.close()
        interrupt?.close()
        control = nil
        interrupt = nil
    }
}
