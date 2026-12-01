//
//  SetupTests.swift
//  PadBridge
//
//  What `padbridge install` writes, and what the bridge remembers.
//

import Testing
@testable import PadBridgeCore

@Suite("Install")
struct SetupTests {

    /// The shape of Debian's main.conf: settings commented out at their
    /// defaults.
    static let mainConf = """
        [General]

        # Default adapter name
        #Name = BlueZ

        # Default device class. Only the major and minor device class bits are
        # considered. Defaults to '0x000000'.
        #Class = 0x000100

        DiscoverableTimeout = 180

        [BR]
        #PageScanType =

        [Policy]
        #AutoEnable=true
        """

    @Test("A commented-out setting is replaced where it is")
    func replacesComment() {
        var conf = BlueZMainConf(Self.mainConf)
        conf.set("Name", "Wireless Controller", in: "General")
        #expect(conf.lines[3] == "Name = Wireless Controller")
        #expect(conf.value("Name", in: "General") == "Wireless Controller")
    }

    @Test("A set one is changed, a missing one is added at its section's end")
    func changesAndAdds() {
        var conf = BlueZMainConf(Self.mainConf)
        conf.set("DiscoverableTimeout", "0", in: "General")
        conf.set("FastConnectable", "true", in: "General")
        #expect(conf.value("DiscoverableTimeout", in: "General") == "0")
        let general = conf.lines.firstIndex(of: "DiscoverableTimeout = 0")!
        #expect(conf.lines[general + 1] == "FastConnectable = true")
        #expect(conf.lines[general + 3] == "[BR]")
    }

    @Test("A missing section is added")
    func addsSection() {
        var conf = BlueZMainConf("[General]\nName = X\n")
        conf.set("AutoEnable", "true", in: "Policy")
        #expect(conf.text == "[General]\nName = X\n\n[Policy]\nAutoEnable = true\n")
    }

    @Test("The bridge's settings: a DualShock 4 to whoever looks")
    func bridgeSettings() {
        var conf = BlueZMainConf(Self.mainConf)
        conf.applyBridgeSettings()
        #expect(conf.value("Name", in: "General") == "Wireless Controller")
        #expect(conf.value("Class", in: "General") == "0x002508")
        #expect(conf.value("DeviceID", in: "General") == "usb:054C:09CC:0100")
        #expect(conf.value("ControllerMode", in: "General") == "bredr")
        #expect(conf.value("AutoEnable", in: "Policy") == "true")
        // Running it again changes nothing.
        let once = conf.text
        conf.applyBridgeSettings()
        #expect(conf.text == once)
    }

    @Test("bluetoothd starts as its unit says, without the plugins in the way")
    func bluetoothdOverride() {
        let unit = "[Service]\nType=dbus\nExecStart=/usr/libexec/bluetooth/bluetoothd\nNotifyAccess=main\n"
        let override = bluetoothServiceOverride(unit: unit)
        #expect(override?.contains("ExecStart=\nExecStart=/usr/libexec/bluetooth/bluetoothd --noplugin=input,sixaxis,hostname\n") == true)

        let withPlugins = "ExecStart=/usr/libexec/bluetooth/bluetoothd -E --noplugin=sap,input\n"
        #expect(bluetoothServiceOverride(unit: withPlugins)?.contains(
            "ExecStart=/usr/libexec/bluetooth/bluetoothd -E --noplugin=input,sixaxis,hostname,sap\n"
        ) == true)
        #expect(bluetoothServiceOverride(unit: "[Service]\n") == nil)
    }

    @Test("The bridge's memory reads back as written")
    func memoryRoundTrip() throws {
        let memory = BridgeMemory(
            host: BluetoothAddress("AA:BB:CC:DD:EE:FF"),
            controllers: [try #require(BluetoothAddress("00:26:5C:01:02:03")), try #require(BluetoothAddress("00:26:5C:0A:0B:0C"))]
        )
        #expect(BridgeMemory(text: memory.text) == memory)
        #expect(memory.text.hasPrefix("host AA:BB:CC:DD:EE:FF\ncontroller 00:26:5C:01:02:03\n"))
        #expect(BridgeMemory(text: "garbage\nhost nope\n") == BridgeMemory())
    }

    @Test("Addresses read and write in their usual form")
    func addresses() {
        let address = BluetoothAddress("aa:bb:cc:01:02:03")
        #expect(address?.description == "AA:BB:CC:01:02:03")
        #expect(address?.bluezNode == "dev_AA_BB_CC_01_02_03")
        #expect(BluetoothAddress("AA:BB:CC:01:02") == nil)
        #expect(BluetoothAddress("AA:BB:CC:01:02:GG") == nil)
    }
}
