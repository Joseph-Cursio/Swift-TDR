// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeychainProbe",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "Probe"),
        .testTarget(name: "ProbeTests", dependencies: ["Probe"]),
    ]
)
