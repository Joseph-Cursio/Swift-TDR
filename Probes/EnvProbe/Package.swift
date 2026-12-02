// swift-tools-version: 6.0
// M0 probe package (§16 M0): what a test process sees under revid's environment (§12.6, EX-10,
// EX-11). Not built by the root package; run ./run.sh.
import PackageDescription

let package = Package(
    name: "EnvProbe",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "EnvReport", linkerSettings: [.linkedFramework("Security")]),
        .testTarget(name: "SwiftTestingEnvTests", dependencies: ["EnvReport"]),
        .testTarget(name: "XCTestEnvTests", dependencies: ["EnvReport"]),
    ]
)
