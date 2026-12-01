//
//  USB.swift
//  padbridge
//
//  A PS3 controller plugged into the Pi's USB port is told to connect to
//  the Pi from now on: its host address is set over hidraw, the way the PS3
//  itself pairs a controller.
//

#if os(Linux)
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import CLinuxBluetooth
import PadBridgeCore

final class SixaxisUSBPairing {

    /// The hidraw nodes of controllers already paired while plugged in.
    private var handled: Set<String> = []

    /// Look at the hidraw devices and pair any PS3 controller newly plugged
    /// in with `host`. Returns the controllers paired.
    func scan(host: BluetoothAddress) -> [BluetoothAddress] {
        var present: Set<String> = []
        var paired: [BluetoothAddress] = []
        for index in 0..<16 {
            let node = "hidraw\(index)"
            guard let uevent = readText("/sys/class/hidraw/\(node)/device/uevent"),
                  Sixaxis.isUSBController(uevent: uevent) else { continue }
            present.insert(node)
            guard !handled.contains(node) else { continue }
            handled.insert(node)
            if let controller = pair("/dev/\(node)", host: host) {
                paired.append(controller)
            }
        }
        handled.formIntersection(present)
        return paired
    }

    private func pair(_ path: String, host: BluetoothAddress) -> BluetoothAddress? {
        let fd = clb_open(path, O_RDWR, 0)
        guard fd >= 0 else {
            journal("\(path): \(SystemError("open"))")
            return nil
        }
        defer { close(fd) }

        var deviceReport = [UInt8](repeating: 0, count: 18)
        deviceReport[0] = 0xF2
        guard clb_hidraw_feature(fd, 0, &deviceReport, deviceReport.count) >= 0,
              let controller = Sixaxis.address(fromReport: deviceReport) else {
            journal("\(path): \(SystemError("read the controller's address"))")
            return nil
        }

        var hostReport = [UInt8](repeating: 0, count: 8)
        hostReport[0] = 0xF5
        if clb_hidraw_feature(fd, 0, &hostReport, hostReport.count) >= 0, Sixaxis.host(fromReport: hostReport) == host {
            journal("\(controller): PS3 controller on USB, already paired")
            return controller
        }

        var request = Sixaxis.setHostRequest(host)
        guard clb_hidraw_feature(fd, 1, &request, request.count) >= 0 else {
            journal("\(controller): \(SystemError("pair the PS3 controller"))")
            return nil
        }
        journal("\(controller): PS3 controller paired over USB — unplug it and press PS")
        return controller
    }
}

/// Make the adapter connectable — page scan on — through the kernel's mgmt
/// interface, so a PS3 controller can connect while the Pi isn't
/// discoverable.
func setConnectable(adapter index: UInt16 = 0) {
    let fd = clb_mgmt_open()
    guard fd >= 0 else {
        journal("mgmt: \(SystemError("open"))")
        return
    }
    defer { close(fd) }
    // MGMT_OP_SET_CONNECTABLE (0x0007) on the adapter, one byte: on.
    let command: [UInt8] = [0x07, 0x00, UInt8(index & 0xFF), UInt8(index >> 8), 0x01, 0x00, 0x01]
    guard socketSend(fd, command) == command.count else {
        journal("mgmt: \(SystemError("set connectable"))")
        return
    }
    // The answer: Command Complete (0x0001) or Command Status (0x0002),
    // then the opcode and a status byte.
    var poller = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
    var reply = [UInt8](repeating: 0, count: 64)
    while poll(&poller, 1, 1000) > 0 {
        let count = reply.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
        guard count >= 9 else { return }
        let event = UInt16(reply[0]) | UInt16(reply[1]) << 8
        let opcode = UInt16(reply[6]) | UInt16(reply[7]) << 8
        guard event == 0x0001 || event == 0x0002, opcode == 0x0007 else { continue }
        if reply[8] != 0 {
            journal("mgmt: set connectable failed, status \(reply[8])")
        }
        return
    }
}
#endif
