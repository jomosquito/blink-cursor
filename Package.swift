// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BlinkCursor",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "GazeCore"),
        .executableTarget(
            name: "BlinkCursor",
            dependencies: ["GazeCore"],
            // AVFoundation and Vision call back on their own queues; the app hops to the main queue itself.
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "GazeCoreTests", dependencies: ["GazeCore"]),
    ]
)
