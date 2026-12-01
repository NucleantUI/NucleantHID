//
//  main.swift
//  padbridge
//
//  padbridge run       the bridge (what the systemd service starts)
//  padbridge install   set the Pi up for it — BlueZ settings, the service —
//                      and (re)start it; run as root
//  padbridge pair      pairing mode: the phone can find "Wireless Controller"
//                      for the next two minutes
//

#if os(Linux)
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

let arguments = CommandLine.arguments.dropFirst()
switch arguments.first ?? "run" {
case "run":
    do {
        try BridgeDaemon().run()
    } catch {
        journal("padbridge: \(error)")
        exit(1)
    }
case "install":
    do {
        try Installer().install()
    } catch {
        journal("padbridge install: \(error)")
        exit(1)
    }
case "pair":
    do {
        try BridgeDaemon.requestPairingMode()
    } catch {
        journal("padbridge pair: \(error)")
        exit(1)
    }
default:
    journal("usage: padbridge [run | install | pair]")
    exit(2)
}

#else
import Darwin

// The bridge needs BlueZ and Linux's Bluetooth sockets: it is built for
// the Pi (aarch64-swift-linux-musl), and only its core is tested here.
fputs("padbridge runs on Linux with BlueZ; build it with --swift-sdk aarch64-swift-linux-musl\n", stderr)
exit(1)
#endif
