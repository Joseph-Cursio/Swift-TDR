// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Digits",
    products: [.library(name: "Digits", targets: ["Digits"])],
    dependencies: [
        .package(url: "https://github.com/x-sheep/swift-property-based.git", exact: "2.0.1"),
    ],
    targets: [
        .target(name: "Digits"),
        .testTarget(
            name: "DigitsTests",
            dependencies: ["Digits", .product(name: "PropertyBased", package: "swift-property-based")]
        ),
    ]
)
