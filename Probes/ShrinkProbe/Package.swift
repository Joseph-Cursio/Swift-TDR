// swift-tools-version: 6.0
// M0 probe package (§16 M0, SW-20): how long a failing swift-property-based 2.0.1 property takes to
// shrink, by input shape. Not built by the root package; run ./run.sh.
import PackageDescription

let package = Package(
    name: "ShrinkProbe",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/x-sheep/swift-property-based.git", exact: "2.0.1"),
    ],
    targets: [
        .testTarget(
            name: "ShrinkProbeTests",
            dependencies: [.product(name: "PropertyBased", package: "swift-property-based")]
        ),
    ]
)
