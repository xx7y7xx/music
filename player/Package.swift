// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MusicPlayer",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "PlayerCore", targets: ["PlayerCore"]),
        .executable(name: "MusicPlayer", targets: ["MusicPlayer"])
    ],
    targets: [
        .target(name: "PlayerCore"),
        .executableTarget(
            name: "MusicPlayer",
            dependencies: ["PlayerCore"]
        ),
        .testTarget(
            name: "PlayerCoreTests",
            dependencies: ["PlayerCore"]
        )
    ],
    swiftLanguageModes: [.v5]
)
