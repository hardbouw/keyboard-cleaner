// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KeyboardCleaner",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "UnlockCore"),
        .executableTarget(name: "KeyboardCleaner", dependencies: ["UnlockCore"],
                          exclude: ["About/embed.py", "About/SYNCED_FROM_ABOUTKIT"]),
        .testTarget(name: "UnlockCoreTests", dependencies: ["UnlockCore"]),
    ]
)
