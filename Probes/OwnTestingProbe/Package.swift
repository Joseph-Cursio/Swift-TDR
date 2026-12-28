// swift-tools-version:6.0
import PackageDescription

// OwnTests uses the swift-testing release run.sh names, not the toolchain's. PlainTests, the toolchain's, is there only
// when run.sh asks for it.
let version = Version(stringLiteral: Context.environment["OWN_TESTING_VERSION"] ?? "0.99.0")
let plain: [Target] = Context.environment["OWN_TESTING_PLAIN"] == nil
    ? [] : [.testTarget(name: "PlainTests", dependencies: ["Lib"])]

let package = Package(
    name: "OwnTestingProbe",
    platforms: [.macOS(.v14)],
    products: [.library(name: "Lib", targets: ["Lib"])],
    dependencies: [.package(url: "https://github.com/swiftlang/swift-testing.git", exact: version)],
    targets: [
        .target(name: "Lib"),
        .testTarget(name: "OldTests", dependencies: ["Lib"]),
        .testTarget(name: "OwnTests", dependencies: ["Lib", .product(name: "Testing", package: "swift-testing")]),
    ] + plain
)
