// swift-tools-version: 5.9
import PackageDescription

// CidrioKit holds everything that doesn't need a screen: the Cider protocol
// client, discovery, pairing and lyrics parsing. It only depends on Foundation,
// so it is unit-tested on CI without a simulator.
let package = Package(
    name: "CidrioKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "CidrioKit", targets: ["CidrioKit"]),
    ],
    targets: [
        .target(name: "CidrioKit"),
        .testTarget(
            name: "CidrioKitTests",
            dependencies: ["CidrioKit"]
        ),
    ]
)
