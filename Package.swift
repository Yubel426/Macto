// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Macto",
    defaultLocalization: "zh-Hans",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Macto",
            path: "Sources/Macto",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "MactoTests",
            dependencies: ["Macto"],
            path: "Tests/MactoTests"
        )
    ]
)
