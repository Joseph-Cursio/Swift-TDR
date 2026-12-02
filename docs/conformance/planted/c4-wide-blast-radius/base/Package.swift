// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tariff",
    products: [
        .library(name: "Core", targets: ["Core"]),
        .library(name: "Other", targets: ["Other"]),
    ],
    targets: [
        .target(name: "Core", resources: [.copy("rates.txt")]),
        .target(name: "Other"),
        .testTarget(name: "OtherTests", dependencies: ["Other"]),
    ]
)
