// swift-tools-version: 6.3

import PackageDescription

// The pad bridge: what the Raspberry Pi Zero 2 W runs to be a game controller.
// A PS3 controller connects to it over Bluetooth; it shows itself to the
// phone as a DualShock 4 and relays the controller's input to it, and the
// phone's rumble and light back.
//
// The daemon runs on Linux with BlueZ. Build it for the Pi with the Static
// Linux SDK:
//
//     swiftly run swift build -c release --swift-sdk aarch64-swift-linux-musl --product padbridge
//
// `PadBridgeCore` is everything that is not the operating system — the
// reports, HIDP, D-Bus messages, the bridge itself — so its tests also run
// on the Mac with `swift test`.

let package = Package(
    name: "PadBridge",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "padbridge", targets: ["padbridge"]),
    ],
    targets: [
        // L2CAP sockets, hidraw and mgmt ioctls: C structs and a variadic
        // ioctl Swift can't spell itself. Empty off Linux.
        .target(name: "CLinuxBluetooth"),
        .target(name: "PadBridgeCore"),
        .executableTarget(
            name: "padbridge",
            dependencies: ["PadBridgeCore", "CLinuxBluetooth"]
        ),
        .testTarget(
            name: "PadBridgeCoreTests",
            dependencies: ["PadBridgeCore"]
        ),
    ]
)
