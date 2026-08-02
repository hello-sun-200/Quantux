// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "QuantuxCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "QuantuxCore", targets: ["QuantuxCore"])
    ],
    targets: [
        .target(name: "QuantuxCore", path: "Sources/QuantuxCore"),
        .testTarget(
            name: "QuantuxCoreTests",
            dependencies: ["QuantuxCore"],
            path: "Tests/QuantuxCoreTests"
        )
    ]
)
