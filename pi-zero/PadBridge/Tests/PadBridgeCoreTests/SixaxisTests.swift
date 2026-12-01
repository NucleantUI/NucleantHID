//
//  SixaxisTests.swift
//  PadBridge
//

import Testing
@testable import PadBridgeCore

/// A PS3 controller input report: ID 0x01, 49 bytes, sticks centred.
func sixaxisReport(_ change: (inout [UInt8]) -> Void = { _ in }) -> [UInt8] {
    var report = [UInt8](repeating: 0, count: 49)
    report[0] = 0x01
    report[6] = 0x80
    report[7] = 0x80
    report[8] = 0x80
    report[9] = 0x80
    report[30] = 0x05
    change(&report)
    return report
}

@Suite("PS3 controller")
struct SixaxisTests {

    @Test("Its buttons, sticks and triggers read into the pad")
    func readsInput() {
        let controller = Sixaxis()
        let read = controller.read(sixaxisReport { report in
            report[2] = 0x01 | 0x08 | 0x10 | 0x20   // Select, Start, up, right
            report[3] = 0x01 | 0x04 | 0x40          // L2, L1, cross
            report[4] = 0x01                        // PS
            report[6] = 0x00
            report[9] = 0xFF
            report[18] = 0x7F                       // L2 pressure
        })
        #expect(read)
        let pad = controller.pad
        #expect(pad.buttons == [.share, .options, .up, .right, .l2, .l1, .cross, .ps])
        #expect(pad.leftX == 0x00)
        #expect(pad.rightY == 0xFF)
        #expect(pad.l2 == 0x7F)
        #expect(pad.r2 == 0)
        #expect(pad.battery == 100)
        #expect(!pad.isPluggedIn)
    }

    @Test("A trigger pressed without pressure data reads fully pressed")
    func triggerWithoutPressure() {
        let controller = Sixaxis()
        controller.read(sixaxisReport { $0[3] = 0x02 })
        #expect(controller.pad.r2 == 0xFF)
    }

    static let batteries: [(UInt8, UInt8, Bool, Bool)] = [
        (0x02, 25, false, false), (0x04, 75, false, false),
        (0xEE, 100, true, true), (0xEF, 100, true, false),
    ]

    @Test("Battery levels, charging and charged", arguments: batteries)
    func battery(status: UInt8, level: UInt8, pluggedIn: Bool, charging: Bool) {
        let controller = Sixaxis()
        controller.read(sixaxisReport { $0[30] = status })
        #expect(controller.pad.battery == level)
        #expect(controller.pad.isPluggedIn == pluggedIn)
        #expect(controller.pad.isCharging == charging)
    }

    @Test("Reports that say nothing are skipped")
    func skipsEmptyReports() {
        let controller = Sixaxis()
        controller.read(sixaxisReport { $0[3] = 0x40 })
        #expect(!controller.read(sixaxisReport { $0[1] = 0xFF }))
        #expect(!controller.read([0x01, 0x00]))
        #expect(!controller.read([0x02] + [UInt8](repeating: 0, count: 48)))
        #expect(controller.pad.buttons == [.cross])
    }

    @Test("The output report sets LEDs and rumble where the controller reads them")
    func outputReport() {
        let report = Sixaxis().outputReport(leds: 0b0101, strongRumble: 0x80, weakRumble: 1)
        #expect(report.count == 36)
        #expect(report[0] == 0x01)
        // Small motor on, big motor at 0x80, both for good.
        #expect(Array(report[2...5]) == [0xFF, 0x01, 0xFF, 0x80])
        // LED 1 is bit 1.
        #expect(report[10] == 0b1010)
        #expect(Array(report[11..<16]) == [0xFF, 0x27, 0x10, 0x00, 0x32])
    }

    @Test("USB pairing reports")
    func usbPairing() throws {
        let host = try #require(BluetoothAddress("B8:27:EB:01:02:03"))
        #expect(Sixaxis.setHostRequest(host) == [0xF5, 0x01, 0xB8, 0x27, 0xEB, 0x01, 0x02, 0x03])
        // What a controller answers: the address after two bytes.
        #expect(Sixaxis.host(fromReport: [0x01, 0x00, 0xB8, 0x27, 0xEB, 0x01, 0x02, 0x03]) == host)
        // As a controller dumps it.
        let deviceReport: [UInt8] = [0xF2, 0xFF, 0xFF, 0x00, 0x00, 0x26, 0x5C, 0x01, 0x02, 0x03, 0x00, 0x03, 0x40, 0x80, 0x18, 0x01, 0x8A, 0x00]
        #expect(Sixaxis.address(fromReport: deviceReport) == BluetoothAddress("00:26:5C:01:02:03"))
    }

    @Test("A PS3 controller on USB is known by its hidraw uevent")
    func usbUEvent() {
        let uevent = "DRIVER=sony\nHID_ID=0003:0000054C:00000268\nHID_NAME=Sony PLAYSTATION(R)3 Controller\n"
        #expect(Sixaxis.isUSBController(uevent: uevent))
        #expect(!Sixaxis.isUSBController(uevent: "HID_ID=0005:0000054C:00000268\n"))
        #expect(!Sixaxis.isUSBController(uevent: "HID_ID=0003:0000054C:000009CC\n"))
    }
}
