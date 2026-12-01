//
//  Linux.swift
//  padbridge
//
//  The little of Linux the daemon uses directly: logging, errors, files,
//  running a command, the clock.
//

#if os(Linux)
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import CLinuxBluetooth

/// A line in the log: stderr, which systemd's journal keeps.
func journal(_ message: String) {
    let line = Array((message + "\n").utf8)
    _ = line.withUnsafeBytes { write(STDERR_FILENO, $0.baseAddress, $0.count) }
}

/// A failed system call, with what errno says about it.
struct SystemError: Error, CustomStringConvertible {
    let description: String

    init(_ what: String) {
        description = "\(what): \(String(cString: strerror(errno)))"
    }

    init(message: String) {
        description = message
    }
}

/// The whole file at `path`, or `nil` when it can't be read.
func readBytes(_ path: String) -> [UInt8]? {
    let fd = clb_open(path, O_RDONLY, 0)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    var bytes: [UInt8] = []
    var chunk = [UInt8](repeating: 0, count: 65536)
    while true {
        let count = chunk.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
        if count < 0 {
            if errno == EINTR { continue }
            return nil
        }
        if count == 0 { return bytes }
        bytes += chunk[0..<count]
    }
}

func readText(_ path: String) -> String? {
    readBytes(path).map { String(decoding: $0, as: UTF8.self) }
}

/// Write `bytes` to `path` whole: to a temporary file next to it, then
/// renamed over it, so a reader never sees half of it.
func writeFile(_ path: String, _ bytes: [UInt8], mode: UInt32 = 0o644) throws {
    let temporary = path + ".padbridge-new"
    let fd = clb_open(temporary, O_WRONLY | O_CREAT | O_TRUNC, mode)
    guard fd >= 0 else { throw SystemError("open \(temporary)") }
    var written = 0
    while written < bytes.count {
        let count = bytes[written...].withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        if count < 0 {
            if errno == EINTR { continue }
            let error = SystemError("write \(temporary)")
            close(fd)
            unlink(temporary)
            throw error
        }
        written += count
    }
    // The mode asked for, whatever the umask took away.
    fchmod(fd, mode_t(mode))
    close(fd)
    guard rename(temporary, path) == 0 else {
        let error = SystemError("rename \(temporary)")
        unlink(temporary)
        throw error
    }
}

func writeFile(_ path: String, _ text: String, mode: UInt32 = 0o644) throws {
    try writeFile(path, Array(text.utf8), mode: mode)
}

/// Make the directory at `path` and the ones above it that are missing.
func makeDirectories(_ path: String) {
    var current = ""
    for part in path.split(separator: "/") {
        current += "/" + part
        mkdir(current, 0o755)
    }
}

/// Run a command and wait for it. Its exit status, -1 when it couldn't run.
@discardableResult
func runCommand(_ arguments: [String]) -> Int32 {
    var pointers: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) }
    pointers.append(nil)
    defer { pointers.forEach { free($0) } }
    return clb_run(&pointers)
}

/// Monotonic microseconds since the daemon started.
struct Clock {
    private let start = ContinuousClock.now

    var now: UInt64 {
        let elapsed = start.duration(to: .now).components
        return UInt64(elapsed.seconds) * 1_000_000 + UInt64(elapsed.attoseconds / 1_000_000_000_000)
    }
}
#endif
