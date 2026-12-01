// swift-tools-version: 6.3

import Foundation
import PackageDescription

// The NucleantHID showcase: a gamepad tester, built on the enclosing
// package. Its own package, so NucleantHID itself has no UI.
//
//     swiftly run swift run GamepadTester

/// The same switch as NucleantHID's own manifest: both have to take
/// NucleantUI from the same place.
let devMode: Bool = ["1", "true", "yes"].contains(
    (ProcessInfo.processInfo.environment["NUCLEANT_LOCAL_DEV"] ?? "").lowercased()
)

func nucleantUI() -> Package.Dependency {
    if devMode {
        return .package(path: "../../../NucleantUI")
    }
    return .package(url: "https://github.com/NucleantUI/NucleantUI.git", .upToNextMinor(from: "0.3.14"))
}

let package = Package(
    name: "GamepadTester",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
    ],
    dependencies: [
        .package(path: "../.."),
        nucleantUI(),
    ],
    targets: [
        .executableTarget(
            name: "GamepadTester",
            dependencies: [
                .product(name: "NucleantHID", package: "NucleantHID"),
                .product(name: "NucleantUI", package: "NucleantUI"),
            ]
        ),
    ]
)
