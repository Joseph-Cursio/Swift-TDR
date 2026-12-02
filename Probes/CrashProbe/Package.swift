// swift-tools-version: 6.0
// M0 probe package (§16 M0): what an isolated CRASH rerun leaves behind on each channel (EX-9,
// SW-19). Not built by the root package; run ./run.sh.
import PackageDescription

let package = Package(
    name: "CrashProbe",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CrashLib"),
        .testTarget(name: "CrashSwiftTestingTests", dependencies: ["CrashLib"]),
        .testTarget(name: "CrashXCTestTests", dependencies: ["CrashLib"]),
    ]
)
