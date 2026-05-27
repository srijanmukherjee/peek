// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Peek",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Peek",
            dependencies: ["PeekCore"],
            path: "Sources/Peek"
        ),
        .target(
            name: "PeekCore",
            path: "Sources/PeekCore"
        ),
        .testTarget(
            name: "PeekCoreTests",
            dependencies: ["PeekCore"],
            path: "Tests/PeekCoreTests"
        ),
    ]
)
