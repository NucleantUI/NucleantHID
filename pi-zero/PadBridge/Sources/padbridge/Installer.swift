//
//  Installer.swift
//  padbridge
//
//  `padbridge install`, as root: the binary in /usr/local/bin, BlueZ set
//  up to look like a DualShock 4 and to leave the HID channels and PS3
//  controllers to the bridge, the bridge's service — then bluetoothd and
//  the bridge (re)started. Running it again updates what changed.
//

#if os(Linux)
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import PadBridgeCore

final class Installer {

    let binaryPath = "/usr/local/bin/padbridge"
    let mainConfPath = "/etc/bluetooth/main.conf"
    let bluetoothDropInDirectory = "/etc/systemd/system/bluetooth.service.d"
    let servicePath = "/etc/systemd/system/padbridge.service"

    func install() throws {
        guard getuid() == 0 else { throw SystemError(message: "run it as root: sudo padbridge install") }

        try installBinary()
        try configureBlueZ()
        try configureBluetoothService()
        try writeFile(servicePath, padbridgeServiceUnit)
        makeDirectories("/var/lib/padbridge")

        runCommand(["systemctl", "daemon-reload"])
        // Raspberry Pi OS can start with the radio blocked.
        runCommand(["rfkill", "unblock", "bluetooth"])
        guard runCommand(["systemctl", "restart", "bluetooth.service"]) == 0 else {
            throw SystemError(message: "bluetooth.service didn't restart")
        }
        runCommand(["systemctl", "enable", "padbridge.service"])
        guard runCommand(["systemctl", "restart", "padbridge.service"]) == 0 else {
            throw SystemError(message: "padbridge.service didn't start")
        }
        journal("padbridge installed and running: journalctl -u padbridge -f")
    }

    /// This binary, copied to /usr/local/bin unless it is already that one.
    private func installBinary() throws {
        var path = [CChar](repeating: 0, count: 4096)
        let length = readlink("/proc/self/exe", &path, path.count - 1)
        guard length > 0 else { throw SystemError("readlink /proc/self/exe") }
        let me = String(decoding: path[0..<length].map { UInt8(bitPattern: $0) }, as: UTF8.self)
        guard me != binaryPath else { return }
        guard let bytes = readBytes(me) else { throw SystemError("read \(me)") }
        makeDirectories("/usr/local/bin")
        try writeFile(binaryPath, bytes, mode: 0o755)
    }

    private func configureBlueZ() throws {
        let original = readText(mainConfPath) ?? ""
        var conf = BlueZMainConf(original)
        conf.applyBridgeSettings()
        if conf.text != original {
            makeDirectories("/etc/bluetooth")
            try writeFile(mainConfPath, conf.text)
        }
    }

    private func configureBluetoothService() throws {
        let unitPaths = ["/usr/lib/systemd/system/bluetooth.service", "/lib/systemd/system/bluetooth.service"]
        guard let unit = unitPaths.lazy.compactMap(readText).first,
              let dropIn = bluetoothServiceOverride(unit: unit) else {
            throw SystemError(message: "bluetooth.service not found: is BlueZ installed? (sudo apt install bluez)")
        }
        makeDirectories(bluetoothDropInDirectory)
        try writeFile(bluetoothDropInDirectory + "/padbridge.conf", dropIn)
    }
}
#endif
