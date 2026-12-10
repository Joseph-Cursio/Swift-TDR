// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "StreamGrow", targets: [
    .target(name: "Lib"),
    .testTarget(name: "ATests", dependencies: ["Lib"]),
    .testTarget(name: "BTests", dependencies: ["Lib"]),
])
