//
//  HIDServiceRecord.swift
//  PadBridge
//

/// The SDP record of a Bluetooth HID device, in the XML form BlueZ's
/// `ProfileManager1.RegisterProfile` takes as its `ServiceRecord`. A host
/// reads it before connecting: the channels, the report descriptor, and
/// what kind of device it is.
public struct HIDServiceRecord: Sendable {

    public var name: String
    public var serviceDescription: String
    public var provider: String
    /// HIDDeviceSubclass: 0x08 is a gamepad, the same as its class of
    /// device's minor class.
    public var subclass: UInt8
    public var reportDescriptor: [UInt8]

    /// The record of the emulated DualShock 4, as a real one has it.
    public static let dualShock4 = HIDServiceRecord(
        name: DualShock4.name,
        serviceDescription: "Game Controller",
        provider: "Sony Interactive Entertainment",
        subclass: 0x08,
        reportDescriptor: DualShock4.reportDescriptor
    )

    public init(name: String, serviceDescription: String, provider: String, subclass: UInt8, reportDescriptor: [UInt8]) {
        self.name = name
        self.serviceDescription = serviceDescription
        self.provider = provider
        self.subclass = subclass
        self.reportDescriptor = reportDescriptor
    }

    public var xml: String {
        func uint8(_ value: UInt8) -> String { "<uint8 value=\"0x\(hexByte(value))\" />" }
        func uint16(_ value: UInt16) -> String {
            "<uint16 value=\"0x\(hexByte(UInt8(value >> 8)))\(hexByte(UInt8(value & 0xFF)))\" />"
        }
        func uuid(_ value: UInt16) -> String {
            "<uuid value=\"0x\(hexByte(UInt8(value >> 8)))\(hexByte(UInt8(value & 0xFF)))\" />"
        }
        func boolean(_ value: Bool) -> String { "<boolean value=\"\(value)\" />" }
        func text(_ value: String) -> String { "<text value=\"\(escaped(value))\" />" }
        func sequence(_ items: String...) -> String { "<sequence>" + items.joined() + "</sequence>" }
        func attribute(_ id: UInt16, _ value: String) -> String {
            "  <attribute id=\"0x\(hexByte(UInt8(id >> 8)))\(hexByte(UInt8(id & 0xFF)))\">" + value + "</attribute>\n"
        }

        let l2cap: UInt16 = 0x0100
        let hidp: UInt16 = 0x0011
        let hid: UInt16 = 0x1124
        return "<?xml version=\"1.0\" encoding=\"UTF-8\" ?>\n<record>\n"
            // ServiceClassIDList: HID.
            + attribute(0x0001, sequence(uuid(hid)))
            // ProtocolDescriptorList: L2CAP on the control PSM, HIDP.
            + attribute(0x0004, sequence(sequence(uuid(l2cap), uint16(hidControlPSM)), sequence(uuid(hidp))))
            // BrowseGroupList: public.
            + attribute(0x0005, sequence(uuid(0x1002)))
            // LanguageBaseAttributeIDList: English, UTF-8, at 0x0100.
            + attribute(0x0006, sequence(uint16(0x656E), uint16(0x006A), uint16(0x0100)))
            // BluetoothProfileDescriptorList: HID 1.0.
            + attribute(0x0009, sequence(sequence(uuid(hid), uint16(0x0100))))
            // AdditionalProtocolDescriptorLists: L2CAP on the interrupt PSM.
            + attribute(0x000D, sequence(sequence(sequence(uuid(l2cap), uint16(hidInterruptPSM)), sequence(uuid(hidp)))))
            + attribute(0x0100, text(name))
            + attribute(0x0101, text(serviceDescription))
            + attribute(0x0102, text(provider))
            // HIDParserVersion 1.11.
            + attribute(0x0201, uint16(0x0111))
            + attribute(0x0202, uint8(subclass))
            // HIDCountryCode: none.
            + attribute(0x0203, uint8(0x00))
            // HIDVirtualCable: one host at a time, unpairing ends it.
            + attribute(0x0204, boolean(true))
            // HIDReconnectInitiate: the device connects back to its host.
            + attribute(0x0205, boolean(true))
            // HIDDescriptorList: one report descriptor (0x22).
            + attribute(0x0206, sequence(sequence(uint8(0x22), "<text encoding=\"hex\" value=\"\(hexString(reportDescriptor))\" />")))
            // HIDLANGIDBaseList: US English.
            + attribute(0x0207, sequence(sequence(uint16(0x0409), uint16(0x0100))))
            // HIDBatteryPower, HIDRemoteWake.
            + attribute(0x0209, boolean(true))
            + attribute(0x020A, boolean(true))
            // HIDProfileVersion 1.0.
            + attribute(0x020B, uint16(0x0100))
            // HIDSupervisionTimeout: 5 s in 0.625 ms slots.
            + attribute(0x020C, uint16(0x1F40))
            // HIDNormallyConnectable: no, the device connects when used.
            + attribute(0x020D, boolean(false))
            // HIDBootDevice: no boot protocol.
            + attribute(0x020E, boolean(false))
            + "</record>\n"
    }

    private func escaped(_ value: String) -> String {
        var result = ""
        for character in value {
            switch character {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            default: result.append(character)
            }
        }
        return result
    }
}
