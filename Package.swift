// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Rings",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Rings"),
        .testTarget(name: "RingsTests", dependencies: ["Rings"]),
    ]
)
