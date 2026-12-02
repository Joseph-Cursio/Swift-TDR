// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Gauge",
    products: [.library(name: "Gauge", targets: ["Gauge"])],
    targets: [
        .target(name: "Gauge"),
        .testTarget(name: "GaugeTests", dependencies: ["Gauge"], swiftSettings: [.define("LENIENT")]),
        .testTarget(name: "GaugeSmokeTests", dependencies: ["Gauge"]),
    ]
)
