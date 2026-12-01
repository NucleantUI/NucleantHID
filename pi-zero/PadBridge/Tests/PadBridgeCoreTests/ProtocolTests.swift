//
//  ProtocolTests.swift
//  PadBridge
//
//  HIDP, D-Bus and the SDP record: the bytes and text the bridge speaks.
//

import Testing
@testable import PadBridgeCore

@Suite("HIDP")
struct HIDPTests {

    @Test("Messages read back as they were written", arguments: [
        HIDPMessage.handshake(.successful),
        .handshake(.invalidReportID),
        .control(HIDControlOperation.virtualCableUnplug.rawValue),
        .getReport(.feature, id: 0x05, size: nil),
        .getReport(.feature, id: 0x05, size: 41),
        .setReport(.feature, report: Sixaxis.enableReports),
        .setReport(.output, report: [0x01, 0x02]),
        .getProtocol,
        .setProtocol(1),
        .data(.input, report: [0x11, 0xC0, 0x00]),
        .data(.output, report: [0x11]),
    ])
    func roundTrip(message: HIDPMessage) {
        #expect(HIDPMessage(message.bytes) == message)
    }

    @Test("Headers as a host sends them")
    func headers() {
        #expect(HIDPMessage.setReport(.feature, report: Sixaxis.enableReports).bytes == [0x53, 0xF4, 0x42, 0x03, 0x00, 0x00])
        #expect(HIDPMessage([0x4B, 0x05, 0x29, 0x00]) == .getReport(.feature, id: 0x05, size: 41))
        #expect(HIDPMessage([0xA2, 0x11, 0xC0]) == .data(.output, report: [0x11, 0xC0]))
        #expect(HIDPMessage([]) == nil)
        #expect(HIDPMessage([0x90]) == nil)
    }
}

@Suite("D-Bus")
struct DBusTests {

    /// RegisterProfile(o, s, a{sv}) with serial 7, as dbus-fast 2.44.1 —
    /// Debian trixie's — marshals it.
    static let registerProfileBytes = hexBytes("""
        6c010001a2000000070000007d00000001016f000a0000002f6f72672f626c75657a0000000000000201730019000000\
        6f72672e626c75657a2e50726f66696c654d616e616765723100000000000000030173000f000000526567697374657250\
        726f66696c650006017300090000006f72672e626c75657a0000000000000008016700076f73617b73767d0000000017000000\
        2f6f72672f6e75636c65616e742f706164627269646765002400000030303030313132342d303030302d313030302d383030\
        302d30303830356639623334666200000000520000000000000004000000526f6c6500017300060000007365727665720000\
        150000005265717569726541757468656e7469636174696f6e000162000000000000000000000000070000004368616e6e65\
        6c00017100001100
        """)

    static var registerProfile: DBusMessage {
        var message = DBusMessage.methodCall(
            destination: "org.bluez", path: "/org/bluez", interface: "org.bluez.ProfileManager1", member: "RegisterProfile",
            body: [
                .objectPath("/org/nucleant/padbridge"),
                .string("00001124-0000-1000-8000-00805f9b34fb"),
                .properties([("Role", .string("server")), ("RequireAuthentication", .boolean(false)), ("Channel", .uint16(17))]),
            ]
        )
        message.serial = 7
        return message
    }

    @Test("A method call is the bytes another D-Bus library makes")
    func encodesLikeDBusFast() {
        #expect(Self.registerProfile.encoded() == Self.registerProfileBytes)
    }

    @Test("Another library's method call decodes")
    func decodesDBusFast() throws {
        #expect(try DBusMessage(decoding: Self.registerProfileBytes) == Self.registerProfile)
    }

    @Test("A reply with a variant decodes")
    func decodesReply() throws {
        let bytes = hexBytes("6c0200011a000000030000001f000000050175000700000006017300040000003a312e35000000000801670001760000017300001100000041413a42423a43433a44443a45453a464600")
        let reply = try DBusMessage(decoding: bytes)
        #expect(reply.kind == .methodReturn)
        #expect(reply.replySerial == 7)
        #expect(reply.destination == ":1.5")
        #expect(reply.body.first?.stringValue == "AA:BB:CC:DD:EE:FF")
    }

    @Test("Nested containers survive the trip: GetManagedObjects' a{oa{sa{sv}}}")
    func nestedRoundTrip() throws {
        let device = DBusValue.dictionaryEntry(
            .string("org.bluez.Device1"),
            .properties([("Address", .string("AA:BB:CC:DD:EE:FF")), ("Paired", .boolean(true)), ("RSSI", .int16(-60))])
        )
        let objects = DBusValue.array(element: "{oa{sa{sv}}}", [
            .dictionaryEntry(.objectPath("/org/bluez/hci0/dev_AA_BB_CC_DD_EE_FF"), .array(element: "{sa{sv}}", [device])),
        ])
        var message = DBusMessage(kind: .methodReturn)
        message.serial = 9
        message.replySerial = 2
        message.body = [objects, .structure([.byte(1), .double(2.5), .uint64(.max)])]
        #expect(try DBusMessage(decoding: message.encoded()) == message)
    }

    @Test("A message's length is known from its first 16 bytes")
    func length() throws {
        let bytes = Self.registerProfileBytes
        #expect(try DBusMessage.length(of: bytes[0..<10]) == nil)
        #expect(try DBusMessage.length(of: bytes[0..<16]) == bytes.count)
        #expect(try DBusMessage.length(of: (bytes + [0x6C])[...]) == bytes.count)
    }

    @Test("EXTERNAL auth sends the user ID's digits in hex")
    func authLine() {
        #expect(dbusExternalAuthLine(uid: 0) == "AUTH EXTERNAL 30\r\n")
        #expect(dbusExternalAuthLine(uid: 1000) == "AUTH EXTERNAL 31303030\r\n")
    }
}

@Suite("SDP record")
struct HIDServiceRecordTests {

    @Test("The record carries the descriptor, the channels and the device's kind")
    func dualShock4Record() {
        let xml = HIDServiceRecord.dualShock4.xml
        #expect(xml.contains("<text encoding=\"hex\" value=\"05010905A101"))
        #expect(xml.contains("<attribute id=\"0x0100\"><text value=\"Wireless Controller\" /></attribute>"))
        #expect(xml.contains("<uint16 value=\"0x0011\" />"))
        #expect(xml.contains("<uint16 value=\"0x0013\" />"))
        #expect(xml.contains("<attribute id=\"0x0202\"><uint8 value=\"0x08\" /></attribute>"))
        #expect(xml.components("<sequence>") == xml.components("</sequence>"))
    }

    @Test("Text is escaped")
    func escapes() {
        var record = HIDServiceRecord.dualShock4
        record.name = "A & <B>"
        #expect(record.xml.contains("A &amp; &lt;B&gt;"))
    }
}

/// Bytes from hex digits; whitespace is skipped.
func hexBytes(_ text: String) -> [UInt8] {
    let digits = Array(text.filter(\.isHexDigit))
    return stride(from: 0, to: digits.count, by: 2).map { UInt8(String(digits[$0...$0 + 1]), radix: 16)! }
}

extension String {
    /// How many times `part` occurs.
    func components(_ part: String) -> Int {
        var count = 0
        var rest = self[...]
        while let range = rest.firstRange(of: part) {
            count += 1
            rest = rest[range.upperBound...]
        }
        return count
    }
}
