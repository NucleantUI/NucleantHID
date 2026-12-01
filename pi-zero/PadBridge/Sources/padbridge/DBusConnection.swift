//
//  DBusConnection.swift
//  padbridge
//
//  A connection to the system bus: log in, say hello, call methods and wait
//  for their replies, and hand over the calls that come in.
//

#if os(Linux)
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import CLinuxBluetooth
import PadBridgeCore

final class DBusConnection {

    let fd: Int32
    /// The bus's name for this connection.
    private(set) var uniqueName = ""

    private var buffer: [UInt8] = []
    private var serial: UInt32 = 0
    /// Messages that came while waiting for a reply.
    private var queued: [DBusMessage] = []

    init(path: String = "/run/dbus/system_bus_socket") throws {
        fd = clb_unix_connect(path)
        guard fd >= 0 else { throw SystemError("connect to \(path)") }

        // EXTERNAL authentication: the kernel tells the bus who we are.
        try write([0])
        try write(Array(dbusExternalAuthLine(uid: getuid()).utf8))
        let answer = try readLine()
        guard answer.hasPrefix("OK") else { throw SystemError(message: "D-Bus refused: \(answer)") }
        try write(Array("BEGIN\r\n".utf8))

        let hello = try call(.methodCall(
            destination: "org.freedesktop.DBus", path: "/org/freedesktop/DBus",
            interface: "org.freedesktop.DBus", member: "Hello"
        ))
        uniqueName = hello.body.first?.stringValue ?? ""
    }

    deinit {
        close(fd)
    }

    /// Send a message; its serial.
    @discardableResult
    func send(_ message: DBusMessage) throws -> UInt32 {
        var message = message
        serial += 1
        message.serial = serial
        try write(message.encoded())
        return serial
    }

    /// Call a method and wait for its reply; an error reply throws.
    func call(_ message: DBusMessage, timeoutMilliseconds: Int32 = 5000) throws -> DBusMessage {
        let serial = try send(message)
        let member = message.member ?? "?"
        while true {
            if let index = queued.firstIndex(where: { $0.replySerial == serial && $0.kind != .methodCall && $0.kind != .signal }) {
                let reply = queued.remove(at: index)
                if reply.kind == .error {
                    let text = reply.body.first?.stringValue ?? ""
                    throw SystemError(message: "\(member): \(reply.errorName ?? "error") \(text)")
                }
                return reply
            }
            var poller = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&poller, 1, timeoutMilliseconds)
            if ready == 0 { throw SystemError(message: "\(member): no reply") }
            if ready < 0, errno != EINTR { throw SystemError("poll") }
            guard try readAvailable() else { throw SystemError(message: "D-Bus connection closed") }
        }
    }

    /// Read what has come; false when the bus closed the connection.
    func readAvailable() throws -> Bool {
        var chunk = [UInt8](repeating: 0, count: 16384)
        let count = chunk.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, Int32(MSG_DONTWAIT)) }
        if count == 0 { return false }
        if count < 0 {
            if errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR { return true }
            throw SystemError("read from D-Bus")
        }
        buffer += chunk[0..<count]
        while let length = try DBusMessage.length(of: buffer[...]), buffer.count >= length {
            let message = try DBusMessage(decoding: Array(buffer[0..<length]))
            buffer.removeFirst(length)
            queued.append(message)
        }
        return true
    }

    /// The messages that came in and are not replies being waited for.
    func takeMessages() -> [DBusMessage] {
        defer { queued = [] }
        return queued
    }

    private func write(_ bytes: [UInt8]) throws {
        var sent = 0
        while sent < bytes.count {
            let count = socketSend(fd, Array(bytes[sent...]))
            if count < 0 {
                if errno == EINTR { continue }
                if errno == EAGAIN {
                    var poller = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                    poll(&poller, 1, 1000)
                    continue
                }
                throw SystemError("write to D-Bus")
            }
            sent += count
        }
    }

    /// One line of the authentication exchange.
    private func readLine() throws -> String {
        var line: [UInt8] = []
        var byte: UInt8 = 0
        while !(line.last == 0x0A && line.dropLast().last == 0x0D) {
            let count = read(fd, &byte, 1)
            if count < 0, errno == EINTR { continue }
            guard count == 1 else { throw SystemError("read D-Bus authentication") }
            line.append(byte)
        }
        return String(decoding: line.dropLast(2), as: UTF8.self)
    }
}
#endif
