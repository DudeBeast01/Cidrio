// swift-tools-version: 5.9
import PackageDescription

// PlasmaKit holds everything that doesn't need a screen: the Cider protocol
// client, discovery, pairing and lyrics parsing. It only depends on Foundation,
// so it is unit-tested on CI without a simulator.
let package = Package(
    name: "PlasmaKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "PlasmaKit", targets: ["PlasmaKit"]),
    ],
    targets: [
        .target(name: "PlasmaKit"),
        .testTarget(
            name: "PlasmaKitTests",
            dependencies: ["PlasmaKit"]
        ),
    ]
)
