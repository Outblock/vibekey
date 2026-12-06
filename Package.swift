// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VibeKey",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "VibeKey",
            path: "Sources/VibeKey",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
