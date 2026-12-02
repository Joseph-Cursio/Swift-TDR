// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Gauge",
    platforms: [.macOS(.v13)],
    products: [.library(name: "Gauge", targets: ["Gauge"])],
    targets: [
        .target(name: "Gauge", swiftSettings: [.define("GAUGE_METRIC_FIRST")]),
        .testTarget(name: "GaugeTests", dependencies: ["Gauge"]),
        .testTarget(name: "GaugeSmokeTests", dependencies: ["Gauge"]),
    ]
)
