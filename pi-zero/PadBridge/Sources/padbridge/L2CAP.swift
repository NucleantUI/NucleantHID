//
//  L2CAP.swift
//  padbridge
//
//  The HID channels: L2CAP SEQPACKET sockets, one HIDP message per packet.
//

#if os(Linux)
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import CLinuxBluetooth
import PadBridgeCore

/// One open L2CAP channel to a device.
final class L2CAPChannel: HIDChannel {

    let fd: Int32
    let address: BluetoothAddress
    let psm: UInt16
    private(set) var isClosed = false

    init(fd: Int32, address: BluetoothAddress, psm: UInt16) {
        self.fd = fd
        self.address = address
        self.psm = psm
    }

    deinit {
        close()
    }

    func send(_ bytes: [UInt8]) -> Bool {
        guard !isClosed else { return false }
        return socketSend(fd, bytes) == bytes.count
    }

    /// The next message: `nil` when the channel closed, empty when nothing
    /// is waiting.
    func receive() -> [UInt8]? {
        guard !isClosed else { return nil }
        var buffer = [UInt8](repeating: 0, count: 2048)
        let count = buffer.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
        if count > 0 { return Array(buffer[0..<count]) }
        if count < 0, errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR { return [] }
        return nil
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        socketClose(fd)
    }
}

/// A socket listening for devices on one PSM.
final class L2CAPListener {

    let fd: Int32
    let psm: UInt16

    init(psm: UInt16) throws {
        fd = clb_l2cap_listen(psm)
        guard fd >= 0 else { throw SystemError("listen on L2CAP PSM \(psm)") }
        self.psm = psm
    }

    /// A device that connected, or `nil` when none is waiting.
    func accept() -> L2CAPChannel? {
        var bytes = [UInt8](repeating: 0, count: 6)
        let channelFD = clb_l2cap_accept(fd, &bytes)
        guard channelFD >= 0, let address = BluetoothAddress(bytes: bytes) else { return nil }
        return L2CAPChannel(fd: channelFD, address: address, psm: psm)
    }
}

/// A connection the bridge asked for, not open yet: the socket turns
/// writable when it is, or fails.
struct L2CAPConnecting {
    let fd: Int32
    let address: BluetoothAddress
    let psm: UInt16

    /// Start connecting; `nil` when it failed straight away.
    static func start(to address: BluetoothAddress, psm: UInt16) -> L2CAPConnecting? {
        let fd = clb_l2cap_connect(address.bytes, psm)
        guard fd >= 0 else { return nil }
        return L2CAPConnecting(fd: fd, address: address, psm: psm)
    }

    /// Once the socket is writable: the channel, or `nil` when it failed.
    func finish() -> L2CAPChannel? {
        guard clb_socket_error(fd) == 0 else {
            socketClose(fd)
            return nil
        }
        return L2CAPChannel(fd: fd, address: address, psm: psm)
    }
}

func socketSend(_ fd: Int32, _ bytes: [UInt8]) -> Int {
    bytes.withUnsafeBytes { send(fd, $0.baseAddress, $0.count, Int32(MSG_NOSIGNAL)) }
}

func socketClose(_ fd: Int32) {
    close(fd)
}
#endif
