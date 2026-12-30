// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CramCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "CramCore", targets: ["CramCore"])],
    targets: [
        .target(name: "CramCore"),
        .testTarget(name: "CramCoreTests", dependencies: ["CramCore"]),
    ]
)
