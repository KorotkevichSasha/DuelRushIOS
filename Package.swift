// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DuelRushCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "DuelRushCore", targets: ["DuelRushCore"])],
    targets: [
        .target(name: "DuelRushCore", path: "DuelRush/Core"),
        .testTarget(name: "DuelRushCoreTests", dependencies: ["DuelRushCore"], path: "Tests")
    ]
)
