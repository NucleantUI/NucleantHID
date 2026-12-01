// swift-tools-version: 6.3

import Foundation
import PackageDescription

/// Build against the sibling checkout (`../NucleantUI`) or against its
/// releases on GitHub.
///
/// GitHub unless `NUCLEANT_LOCAL_DEV=1` is in the environment: the sibling
/// checkout is used only when that turns it on, never just because it is
/// there.
let devMode: Bool = ["1", "true", "yes"].contains(
    (ProcessInfo.processInfo.environment["NUCLEANT_LOCAL_DEV"] ?? "").lowercased()
)

func nucleantUI() -> Package.Dependency {
    if devMode {
        return .package(path: "../NucleantUI")
    }
    // By version, up to its next minor: its new 0.3.x releases are picked up
    // as they come; its 0.4.0 only once this line is moved to it.
    return .package(url: "https://github.com/NucleantUI/NucleantUI.git", .upToNextMinor(from: "0.3.14"))
}

let package = Package(
    name: "NucleantHID",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
    ],
    products: [
        .library(name: "NucleantHID", targets: ["NucleantHID"]),
    ],
    dependencies: [
        nucleantUI(),
    ],
    targets: [
        .target(
            name: "NucleantHID",
            dependencies: [
                .product(name: "NucleantUI", package: "NucleantUI"),
            ]
        ),
        .testTarget(
            name: "NucleantHIDTests",
            dependencies: [
                "NucleantHID",
                .product(name: "NucleantUI", package: "NucleantUI"),
            ]
        ),
    ]
)
