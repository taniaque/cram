// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AlliesCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "AlliesCore", targets: ["AlliesCore"])],
    targets: [
        .target(name: "AlliesCore"),
        .testTarget(name: "AlliesCoreTests", dependencies: ["AlliesCore"]),
    ]
)
