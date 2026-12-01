//
//  DualShock4Tests.swift
//  PadBridge
//

import Testing
@testable import PadBridgeCore

@Suite("DualShock 4")
struct DualShock4Tests {

    @Test("The descriptor has the reports a DualShock 4 driver reads, at their sizes")
    func descriptorReportSizes() {
        let descriptor = HIDReportDescriptor(DualShock4.reportDescriptor)
        #expect(DualShock4.reportDescriptor.count == 364)
        // Sizes without the ID byte; hid-playstation's sizes include it.
        #expect(descriptor.size(of: .input, id: 0x01) == 9)
        #expect(descriptor.size(of: .input, id: 0x11) == 77)
        #expect(descriptor.size(of: .output, id: 0x11) == 77)
        #expect(descriptor.size(of: .feature, id: 0x02) == 36)
        #expect(descriptor.size(of: .feature, id: 0x05) == 40)
        #expect(descriptor.size(of: .feature, id: 0xA3) == 48)
        #expect(descriptor.size(of: .feature, id: 0x83) == 63)
        #expect(descriptor.size(of: .feature, id: 0x42) == nil)
    }

    @Test("The Bluetooth calibration report carries a valid CRC")
    func calibrationCRC() {
        let report = DualShock4.bluetoothCalibration
        #expect(report.count == 41)
        #expect(crc32(seed: 0xA3, report[0..<37]) == report.littleEndianUInt32(at: 37))
    }

    @Test("CRC-32 is zlib's")
    func crcIsZlib() {
        #expect(crc32(Array("123456789".utf8)) == 0xCBF4_3926)
    }

    @Test("Report 0x02 is the calibration in USB order")
    func usbCalibrationOrder() {
        let bluetooth = DualShock4.bluetoothCalibration
        let usb = DualShock4.usbCalibration
        #expect(usb.count == 37)
        #expect(usb[0] == 0x02)
        // Biases first, the same.
        #expect(Array(usb[1..<7]) == Array(bluetooth[1..<7]))
        // USB: pitch+ pitch- yaw+ yaw- roll+ roll-; Bluetooth: pitch+ yaw+ roll+ pitch- yaw- roll-.
        let usbOrder = [7, 13, 9, 15, 11, 17]
        for (index, bluetoothOffset) in usbOrder.enumerated() {
            #expect(usb.littleEndianUInt16(at: 7 + 2 * index) == bluetooth.littleEndianUInt16(at: bluetoothOffset))
        }
        #expect(Array(usb[19..<37]) == Array(bluetooth[19..<37]))
    }

    @Test("Before the host reads the calibration it gets the short report")
    func shortReport() {
        let controller = DualShock4()
        var pad = PadState()
        pad.leftX = 0x10
        pad.rightY = 0xF0
        pad.l2 = 0x40
        pad.buttons = [.cross, .l1, .ps]
        let report = controller.inputReport(pad, timestamp: 0)
        #expect(report.count == 10)
        #expect(report[0] == 0x01)
        #expect(report[1] == 0x10)
        #expect(report[4] == 0xF0)
        // No hat (8), cross is bit 5.
        #expect(report[5] == 0x28)
        #expect(report[6] == 0x01)
        #expect(report[7] & 0x03 == 0x01)
        #expect(report[8] == 0x40)
    }

    @Test("After the calibration it sends the full report, signed")
    func fullReport() {
        let controller = DualShock4()
        #expect(controller.featureReport(0x05) == DualShock4.bluetoothCalibration)
        #expect(controller.sendsFullReports)

        var pad = PadState()
        pad.leftY = 0x00
        pad.r2 = 0xFF
        pad.buttons = [.triangle, .options, .up]
        pad.battery = 60
        let report = controller.inputReport(pad, timestamp: 0x1234)
        #expect(report.count == 78)
        #expect(report[0] == 0x11)
        #expect(report[4] == 0x00)
        // Hat up (0) with triangle (bit 7).
        #expect(report[7] == 0x80)
        #expect(report[8] == 0x20)
        #expect(report[11] == 0xFF)
        #expect(report.littleEndianUInt16(at: 12) == 0x1234)
        // Battery 60 %, no cable.
        #expect(report[32] == 6)
        #expect(report[35] == 1)
        #expect(crc32(seed: 0xA1, report[0..<74]) == report.littleEndianUInt32(at: 74))
    }

    static let hats: [(PadButtons, UInt8)] = [
        (.up, 0), ([.up, .right], 1), (.right, 2), ([.right, .down], 3),
        (.down, 4), ([.down, .left], 5), (.left, 6), ([.left, .up], 7), ([], 8), ([.up, .down], 8),
    ]

    @Test("The hat takes every direction and its diagonals", arguments: hats)
    func hat(buttons: PadButtons, hat: UInt8) {
        var pad = PadState()
        pad.buttons = buttons
        #expect(DualShock4().inputReport(pad, timestamp: 0)[5] & 0x0F == hat)
    }

    @Test("The report counter counts")
    func counter() {
        let controller = DualShock4()
        let first = controller.inputReport(PadState(), timestamp: 0)[7] >> 2
        let second = controller.inputReport(PadState(), timestamp: 0)[7] >> 2
        #expect(second == (first + 1) & 0x3F)
    }

    @Test("Plugged in: charging shows its level, full shows 11")
    func batteryByte() {
        let controller = DualShock4()
        _ = controller.featureReport(0x02)
        var pad = PadState()
        pad.isPluggedIn = true
        pad.isCharging = true
        pad.battery = 30
        #expect(controller.inputReport(pad, timestamp: 0)[32] == 0x13)
        pad.isCharging = false
        pad.battery = 100
        #expect(controller.inputReport(pad, timestamp: 0)[32] == 0x1B)
    }

    @Test("An output report gives rumble and light, and what it marks valid only")
    func outputFeedback() {
        let controller = DualShock4()
        var report = [UInt8](repeating: 0, count: 78)
        report[0] = 0x11
        report[1] = 0xC0
        report[3] = 0x03
        report[6] = 0x20
        report[7] = 0xC0
        report[8] = 0x00
        report[9] = 0x00
        report[10] = 0x40
        let feedback = controller.feedback(fromOutputReport: report)
        #expect(feedback == PadFeedback(strongRumble: 0xC0, weakRumble: 0x20, light: PadLight(red: 0, green: 0, blue: 0x40)))
        #expect(controller.sendsFullReports)

        report[3] = 0x02
        #expect(controller.feedback(fromOutputReport: report) == PadFeedback(light: PadLight(red: 0, green: 0, blue: 0x40)))
        #expect(controller.feedback(fromOutputReport: [0x05, 0, 0]) == nil)
    }

    @Test("Other feature reports it has are zeros of their size; ones it hasn't, none")
    func otherFeatureReports() {
        let controller = DualShock4()
        #expect(controller.featureReport(0xA3)?.count == 49)
        let pairing = controller.featureReport(0x06)
        #expect(pairing?.count == 53)
        #expect(pairing?.first == 0x06)
        #expect(controller.featureReport(0x42) == nil)
        #expect(!controller.sendsFullReports)
    }
}
