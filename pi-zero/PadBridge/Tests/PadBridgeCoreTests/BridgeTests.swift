//
//  BridgeTests.swift
//  PadBridge
//
//  The bridge between a PS3 controller and a phone, with both played by
//  the test: channels that record what they are sent, and a system that
//  records what it is asked.
//

import Testing
@testable import PadBridgeCore

final class TestChannel: HIDChannel {
    let name: String
    var sent: [[UInt8]] = []
    var isClosed = false

    init(_ name: String) { self.name = name }

    func send(_ bytes: [UInt8]) -> Bool {
        guard !isClosed else { return false }
        sent.append(bytes)
        return true
    }

    func close() { isClosed = true }

    /// What was sent, read as HIDP, and forgotten.
    func take() -> [HIDPMessage] {
        defer { sent = [] }
        return sent.compactMap(HIDPMessage.init)
    }
}

final class TestSystem: BridgeSystem {
    typealias Channel = TestChannel

    var paired: Set<BluetoothAddress> = []
    var trusted: [BluetoothAddress] = []
    var forgotten: [BluetoothAddress] = []
    var discoverable: Bool?
    var connects: [(BluetoothAddress, UInt16)] = []
    var saved: BridgeMemory?
    var logs: [String] = []

    func isPaired(_ address: BluetoothAddress) -> Bool { paired.contains(address) }
    func trust(_ address: BluetoothAddress) { trusted.append(address) }
    func forget(_ address: BluetoothAddress) { forgotten.append(address) }
    func setDiscoverable(_ discoverable: Bool) { self.discoverable = discoverable }
    func connect(to address: BluetoothAddress, psm: UInt16) { connects.append((address, psm)) }
    func save(_ memory: BridgeMemory) { saved = memory }
    func log(_ message: String) { logs.append(message) }
}

let phone = BluetoothAddress("AA:BB:CC:DD:EE:FF")!
let ps3 = BluetoothAddress("00:26:5C:01:02:03")!

/// A bridge with its system, and the PS3 controller and phone channels.
final class Rig {
    let system = TestSystem()
    let bridge: Bridge<TestSystem>
    let controllerControl = TestChannel("controller control")
    let controllerInterrupt = TestChannel("controller interrupt")
    let hostControl = TestChannel("host control")
    let hostInterrupt = TestChannel("host interrupt")
    var now: UInt64 = 1_000_000

    init(memory: BridgeMemory = BridgeMemory()) {
        bridge = Bridge(system: system, memory: memory)
        system.paired = [phone]
        bridge.start(now: now)
    }

    func connectController() {
        bridge.channelOpened(controllerControl, address: ps3, psm: hidControlPSM, now: now)
        bridge.channelOpened(controllerInterrupt, address: ps3, psm: hidInterruptPSM, now: now)
    }

    func connectPhone() {
        bridge.channelOpened(hostControl, address: phone, psm: hidControlPSM, now: now)
        bridge.channelOpened(hostInterrupt, address: phone, psm: hidInterruptPSM, now: now)
    }

    /// The controller answers the control message it was sent.
    func controllerAcknowledges() {
        bridge.received(HIDPMessage.handshake(.successful).bytes, on: controllerControl, now: now)
    }

    func controllerSends(_ report: [UInt8]) {
        bridge.received(HIDPMessage.data(.input, report: report).bytes, on: controllerInterrupt, now: now)
    }

    func advance(_ microseconds: UInt64) {
        now += microseconds
        bridge.tick(now: now)
    }
}

@Suite("Bridge")
struct BridgeTests {

    @Test("Without a phone it starts in pairing mode")
    func pairsWhenNew() {
        let rig = Rig()
        #expect(rig.system.discoverable == true)
        #expect(rig.bridge.isPairing)
    }

    @Test("With a phone it remembers, it doesn't")
    func quietWhenKnown() {
        let rig = Rig(memory: BridgeMemory(host: phone))
        #expect(rig.system.discoverable == false)
        #expect(!rig.bridge.isPairing)
    }

    @Test("A PS3 controller is enabled, then gets its LEDs — all four while pairing")
    func enablesController() {
        let rig = Rig()
        rig.connectController()
        #expect(rig.bridge.hasController)
        #expect(rig.controllerControl.take() == [.setReport(.feature, report: Sixaxis.enableReports)])

        rig.controllerAcknowledges()
        guard case .setReport(.output, let report) = rig.controllerControl.take().first else {
            Issue.record("no output report")
            return
        }
        #expect(report[10] == 0x0F << 1)
    }

    @Test("A paired phone is the host: remembered, trusted, pairing ends, it gets reports")
    func connectsPhone() {
        let rig = Rig()
        rig.connectPhone()
        #expect(rig.bridge.hasHost)
        #expect(rig.system.saved?.host == phone)
        #expect(rig.system.trusted == [phone])
        #expect(rig.system.discoverable == false)
        guard case .data(.input, let report) = rig.hostInterrupt.take().last else {
            Issue.record("no report")
            return
        }
        #expect(report.first == 0x01)
    }

    @Test("The phone reads the calibration and gets full, signed reports with the controller's input")
    func relaysInput() {
        let rig = Rig()
        rig.connectController()
        rig.controllerAcknowledges()
        rig.connectPhone()

        rig.bridge.received(HIDPMessage.getReport(.feature, id: 0x05, size: nil).bytes, on: rig.hostControl, now: rig.now)
        #expect(rig.hostControl.take() == [.data(.feature, report: DualShock4.bluetoothCalibration)])

        rig.hostInterrupt.sent = []
        rig.controllerSends(sixaxisReport { $0[3] = 0x40 })  // cross
        guard case .data(.input, let report) = rig.hostInterrupt.take().last else {
            Issue.record("no report")
            return
        }
        #expect(report.count == 78)
        #expect(report[0] == 0x11)
        #expect(report[7] & 0x20 != 0)
        #expect(crc32(seed: 0xA1, report[0..<74]) == report.littleEndianUInt32(at: 74))
    }

    @Test("A size-limited feature request gets no more than it asked for")
    func featureSize() {
        let rig = Rig()
        rig.connectPhone()
        rig.bridge.received(HIDPMessage.getReport(.feature, id: 0xA3, size: 10).bytes, on: rig.hostControl, now: rig.now)
        guard case .data(.feature, let report) = rig.hostControl.take().first else {
            Issue.record("no reply")
            return
        }
        #expect(report.count == 10)
        rig.bridge.received(HIDPMessage.getReport(.feature, id: 0x42, size: nil).bytes, on: rig.hostControl, now: rig.now)
        #expect(rig.hostControl.take() == [.handshake(.invalidReportID)])
    }

    @Test("The phone's rumble and light reach the controller")
    func relaysFeedback() {
        let rig = Rig(memory: BridgeMemory(host: phone))
        rig.connectController()
        rig.controllerAcknowledges()
        rig.controllerAcknowledges()
        rig.connectPhone()
        _ = rig.controllerControl.take()

        var output = [UInt8](repeating: 0, count: 78)
        output[0] = 0x11
        output[3] = 0x03
        output[6] = 0x10
        output[7] = 0xA0
        output[8] = 0xFF  // red: player 2
        rig.bridge.received(HIDPMessage.data(.output, report: output).bytes, on: rig.hostInterrupt, now: rig.now)
        guard case .setReport(.output, let report) = rig.controllerControl.take().first else {
            Issue.record("no output report")
            return
        }
        #expect(report[3] == 0x01)
        #expect(report[5] == 0xA0)
        #expect(report[10] == 0x02 << 1)
    }

    static let playerLights: [(PadLight, UInt8)] = [
        (PadLight(red: 0, green: 0, blue: 64), 0x01),
        (PadLight(red: 64, green: 0, blue: 0), 0x02),
        (PadLight(red: 0, green: 64, blue: 0), 0x04),
        (PadLight(red: 64, green: 0, blue: 40), 0x08),
    ]

    @Test("Player colours light the matching LED", arguments: playerLights)
    func playerColours(light: PadLight, leds: UInt8) {
        #expect(Rig().bridge.playerLEDs(light) == leds)
    }

    @Test("Control messages wait for the controller's answer, or a second")
    func controlMessagesWait() {
        let rig = Rig()
        rig.connectController()
        #expect(rig.controllerControl.take().count == 1)
        rig.advance(500_000)
        #expect(rig.controllerControl.take().isEmpty)
        rig.advance(600_000)
        #expect(rig.controllerControl.take().count == 1)
    }

    @Test("When the controller goes, the phone sees everything let go")
    func releasesOnDisconnect() {
        let rig = Rig()
        rig.connectController()
        rig.connectPhone()
        rig.controllerSends(sixaxisReport { $0[3] = 0x40 })
        rig.hostInterrupt.sent = []
        rig.bridge.channelClosed(rig.controllerInterrupt, now: rig.now)
        #expect(!rig.bridge.hasController)
        #expect(rig.controllerControl.isClosed)
        guard case .data(.input, let report) = rig.hostInterrupt.take().last else {
            Issue.record("no report")
            return
        }
        #expect(report[5] == 0x08)
    }

    @Test("While nothing changes the phone still gets a report every 8 ms")
    func keepsReporting() {
        let rig = Rig()
        rig.connectPhone()
        _ = rig.hostInterrupt.take()
        rig.advance(4_000)
        #expect(rig.hostInterrupt.take().isEmpty)
        rig.advance(4_000)
        #expect(rig.hostInterrupt.take().count == 1)
    }

    @Test("With a controller and no phone, it connects back to the phone it had")
    func reconnects() {
        let rig = Rig(memory: BridgeMemory(host: phone))
        rig.connectController()
        rig.advance(1)
        #expect(rig.system.connects.map(\.1) == [hidControlPSM])
        rig.bridge.channelOpened(rig.hostControl, address: phone, psm: hidControlPSM, now: rig.now)
        #expect(rig.system.connects.map(\.1) == [hidControlPSM, hidInterruptPSM])
        rig.bridge.channelOpened(rig.hostInterrupt, address: phone, psm: hidInterruptPSM, now: rig.now)
        #expect(rig.bridge.hasHost)
    }

    @Test("A phone that can't be reached is tried again later")
    func retriesReconnect() {
        let rig = Rig(memory: BridgeMemory(host: phone))
        rig.connectController()
        rig.advance(1)
        rig.bridge.connectFailed(to: phone, psm: hidControlPSM, now: rig.now)
        rig.advance(5_000_000)
        #expect(rig.system.connects.count == 1)
        rig.advance(5_000_000)
        #expect(rig.system.connects.count == 2)
    }

    @Test("Holding PS + Select for three seconds starts pairing mode")
    func pairingCombo() {
        let rig = Rig(memory: BridgeMemory(host: phone))
        rig.connectController()
        rig.controllerSends(sixaxisReport { report in
            report[2] = 0x01
            report[4] = 0x01
        })
        rig.advance(2_000_000)
        #expect(!rig.bridge.isPairing)
        rig.advance(1_000_000)
        #expect(rig.bridge.isPairing)
        #expect(rig.system.discoverable == true)
        rig.advance(Bridge<TestSystem>.pairingDuration)
        #expect(!rig.bridge.isPairing)
        #expect(rig.system.discoverable == false)
    }

    @Test("A phone that unpairs is forgotten, and pairing mode starts")
    func unplug() {
        let rig = Rig()
        rig.connectPhone()
        rig.bridge.received(HIDPMessage.control(HIDControlOperation.virtualCableUnplug.rawValue).bytes, on: rig.hostControl, now: rig.now)
        #expect(rig.system.forgotten == [phone])
        #expect(rig.system.saved?.host == nil)
        #expect(!rig.bridge.hasHost)
        #expect(rig.bridge.isPairing)
    }

    @Test("One controller at a time")
    func secondControllerRefused() {
        let rig = Rig()
        rig.connectController()
        let other = TestChannel("other")
        rig.bridge.channelOpened(other, address: BluetoothAddress("00:26:5C:09:09:09")!, psm: hidControlPSM, now: rig.now)
        #expect(other.isClosed)
    }

    @Test("A controller paired over USB is a controller even if BlueZ knows it")
    func usbPairedController() {
        let rig = Rig()
        rig.system.paired.insert(ps3)
        rig.bridge.controllerPairedOverUSB(ps3)
        #expect(rig.system.saved?.controllers == [ps3])
        rig.connectController()
        #expect(rig.bridge.hasController)
        #expect(!rig.bridge.hasHost)
    }
}
