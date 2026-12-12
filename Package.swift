// swift-tools-version: 5.9
import PackageDescription

// JackdawKit holds everything that doesn't need a screen: the Cider protocol
// client, discovery, pairing and lyrics parsing. It only depends on Foundation,
// so it is unit-tested on CI without a simulator.
let package = Package(
    name: "JackdawKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "JackdawKit", targets: ["JackdawKit"]),
    ],
    targets: [
        .target(name: "JackdawKit"),
        .testTarget(
            name: "JackdawKitTests",
            dependencies: ["JackdawKit"]
        ),
    ]
)
