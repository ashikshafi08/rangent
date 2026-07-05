// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Rangent",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "RangentApp", targets: ["RangentApp"]),
        .executable(name: "RangentBridgeDev", targets: ["RangentBridgeDev"]),
        .library(name: "RangentBridge", targets: ["RangentBridge"])
    ],
    targets: [
        .executableTarget(
            name: "RangentApp",
            dependencies: ["RangentBridge"]
        ),
        .executableTarget(
            name: "RangentBridgeDev",
            dependencies: ["RangentBridge"]
        ),
        .target(
            name: "RangentBridge",
            dependencies: []
        ),
        .testTarget(
            name: "RangentBridgeTests",
            dependencies: ["RangentBridge"]
        )
    ]
)
