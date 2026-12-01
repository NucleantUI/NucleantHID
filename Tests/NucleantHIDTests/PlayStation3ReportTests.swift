//
//  PlayStation3ReportTests.swift
//  NucleantHID
//
//  A PlayStation 3 pad's reports: Select and PS read from its input, which
//  GameController leaves out, and the lights that show its player.
//

import Testing
@testable import NucleantHID

@Suite("PlayStation 3 pads")
struct PlayStation3ReportTests {

    /// An input report a pad sent: the whole d-pad and L2, R2 and L1 held,
    /// neither Select nor PS.
    static let sent: [UInt8] = [
        0x01, 0x00, 0xF0, 0x07, 0x00, 0x00, 0x85, 0x7B, 0x84, 0x81, 0x00, 0x00, 0x00, 0x00, 0x0F, 0x15,
        0x18, 0x10, 0x12, 0xFF, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0xEE, 0x12,
        0x00, 0x00, 0x00, 0x00, 0x12, 0x8F, 0x77, 0x01, 0xC0, 0x02, 0x06, 0x02, 0x56, 0x01, 0xBE, 0x00,
        0x02,
    ]

    func buttons(_ report: [UInt8]) -> Set<GamepadButton>? {
        report.withUnsafeBufferPointer { PlayStation3Report($0)?.buttons }
    }

    @Test("Select and PS, from its input; nothing GameController reads")
    func selectAndPS() {
        #expect(buttons(Self.sent) == [])
        var select = Self.sent
        select[2] |= 0x01
        #expect(buttons(select) == [.options])
        var ps = Self.sent
        ps[4] = 0x01
        #expect(buttons(ps) == [.home])
        ps[2] |= 0x01
        #expect(buttons(ps) == [.options, .home])
    }

    @Test("Only its input report is read")
    func onlyInput() {
        var other = Self.sent
        other[0] = 0xF2
        #expect(buttons(other) == nil)
        #expect(buttons([0x01, 0x00, 0x01]) == nil)
    }

    @Test("Its lights: the player's one, steady; the first for none; motors off")
    func lights() {
        let none = PlayStation3Report.lights(player: nil)
        #expect(none.count == 35)
        #expect(none[0] == 0x01)
        #expect(none[9] == 0x02)
        #expect(PlayStation3Report.lights(player: 0) == none)
        #expect(PlayStation3Report.lights(player: 1)[9] == 0x04)
        #expect(PlayStation3Report.lights(player: 3)[9] == 0x10)
        // Each light's timing: on, not blinking.
        for light in 0..<4 {
            #expect(Array(none[10 + light * 5 ..< 15 + light * 5]) == [0xFF, 0x27, 0x10, 0x00, 0x32])
        }
        // Neither motor runs.
        #expect(none[2] == 0 && none[4] == 0)
    }

    @Test("What starts it: its two feature reports read, then report 1 sent")
    func start() {
        #expect(PlayStation3Report.startFeatures.map(\.id) == [0xF2, 0xF5])
        #expect(PlayStation3Report.startOutput == [0x01])
    }
}
