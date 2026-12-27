// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MetricsProvider",
    platforms: [.macOS(.v14)],
    dependencies: [
        // A sibling checkout of github.com/Joseph-Cursio/SwiftCodeMetrics (README.md names the commit).
        .package(path: "../../../SwiftCodeMetrics"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "603.0.2"),
    ],
    targets: [
        .executableTarget(name: "MetricsProvider", dependencies: [
            "SwiftCodeMetrics",
            .product(name: "SwiftParser", package: "swift-syntax"),
        ]),
    ]
)
