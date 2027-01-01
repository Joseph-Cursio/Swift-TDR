import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D19, E85: a loop over `package.targets` that only touches build settings, and a top-level
/// `package.targets.append(…)` of static target calls, keep the manifest static. The shapes are
/// those of swift-log, swift-http-types, swift-custom-dump, swift-service-lifecycle and
/// swift-argument-parser.
@Suite("E85: settings loops and top-level appends keep a manifest static")
struct ManifestSettingsLoopTests {
    private static let package = """
        // swift-tools-version:6.2
        import PackageDescription

        let package = Package(
            name: "Log",
            products: [.library(name: "Logging", targets: ["Logging"])],
            targets: [
                .target(name: "Logging", exclude: ["CMakeLists.txt"]),
                .testTarget(name: "LoggingTests", dependencies: ["Logging"]),
            ]
        )

        """

    @Test("A loop that reads type or name and changes only settings is static",
          arguments: [
              // swift-log: a where clause on target.type, a local copy of the settings.
              """
              for target in package.targets
              where [.executable, .test, .regular].contains(
                  target.type
              ) {
                  var settings = target.swiftSettings ?? []
                  settings.append(.enableUpcomingFeature("ExistentialAny"))
                  target.swiftSettings = settings
              }
              """,
              // swift-http-types: a switch on target.type, a closure over another constant.
              """
              let macros: KeyValuePairs<String, String> = ["A 1.0": "macOS 10.0"]
              for target in package.targets {
                  switch target.type {
                  case .regular, .test, .executable:
                      var settings = target.swiftSettings ?? []
                      settings += macros.map { name, value in .enableExperimentalFeature("\\(name): \\(value)") }
                      target.swiftSettings = settings
                  case .macro, .plugin, .system, .binary:
                      ()
                  @unknown default:
                      ()
                  }
              }
              """,
              // swift-custom-dump: optional chaining on the settings.
              """
              for target in package.targets {
                target.swiftSettings = target.swiftSettings ?? []
                target.swiftSettings?.append(contentsOf: [.enableUpcomingFeature("MemberImportVisibility")])
              }
              """,
              // swift-service-lifecycle: #if inside the body.
              """
              for target in package.targets {
                  #if compiler(<6.2)
                  if target.swiftSettings == nil {
                      target.swiftSettings = []
                  }
                  target.swiftSettings?.append(.swiftLanguageMode(.v5))
                  #endif
                  if target.name == "Logging" { target.linkerSettings = [] }
              }
              """,
              // Reads in an interpolation, an `if case`, a copy, an array, a comparison and a ternary.
              """
              for target in package.targets {
                  let label = "\\(target.name)"
                  if case .test = target.type { target.cSettings = [] }
                  let kind = target.type
                  target.swiftSettings = target.name == label ? [] : nil
                  _ = (kind, [target.name])
              }
              """,
          ])
    func settingsLoop(loop: String) throws {
        let manifest = Self.package + loop
        let layout = SwiftPackageLayout.parse(manifest: manifest, paths: ["Sources/Logging/CMakeLists.txt"])
        let targets = try #require(layout.targets)
        #expect(targets.map(\.name) == ["Logging", "LoggingTests"])
        #expect(layout.classify("Sources/Logging/CMakeLists.txt").pathClass == .other)
        #expect(ManifestDigest(manifest).isStatic)
    }

    @Test("A loop that touches anything else is not static",
          arguments: [
              "for target in package.targets { target.path = \"Other\" }",
              "for target in package.targets { target.exclude.append(\"x\") }",
              "for target in package.targets { target.dependencies.append(.target(name: \"X\")) }",
              "for target in package.targets { target.name = \"Renamed\" }",
              "for target in package.targets { target.name += \"2\" }",
              // E85: a tuple assignment and a custom `inout` operator write `name` too.
              "for target in package.targets { (target.name, target.swiftSettings) = (\"Renamed\", []) }",
              "infix operator <-\nfunc <- (lhs: inout String, rhs: String) { lhs = rhs }\n"
                  + "for target in package.targets { target.name <- \"Renamed\" }",
              "prefix operator ~~\nprefix func ~~ (value: inout String) { value = \"Renamed\" }\n"
                  + "for target in package.targets { ~~target.name }",
              "for target in package.targets { (target.name) = \"Renamed\" }",
              "for target in package.targets where target.name.hasPrefix(\"L\") { target.swiftSettings = [] }",
              "for target in package.targets { configure(target) }",
              "for target in package.targets { let copy = target; copy.path = \"x\" }",
              "for case let target in package.targets { target.swiftSettings = [] }",
              "for target in package.targets { package.targets.removeAll() }",
              "package.targets.removeAll()",
              "let all = package.targets",
          ])
    func notSettingsLoop(code: String) {
        let manifest = Self.package + code
        #expect(SwiftPackageLayout.parse(manifest: manifest).targets == nil)
        #expect(!ManifestDigest(manifest).isStatic)
    }

    @Test("A top-level append of static target calls adds them, inside #if or not (swift-argument-parser)")
    func topLevelAppend() throws {
        let manifest = Self.package.replacingOccurrences(of: "let package", with: "var package") + """
            #if os(macOS)
            package.targets.append(contentsOf: [
              // Examples
              .executableTarget(
                name: "count-lines",
                dependencies: ["Logging"],
                path: "Examples/count-lines"),
            ])
            #endif
            package.targets.append(.testTarget(name: "ExtraTests", path: "Checks/Extra"))
            """
        let layout = SwiftPackageLayout.parse(manifest: manifest)
        let targets = try #require(layout.targets)
        #expect(targets.map(\.name) == ["ExtraTests", "Logging", "LoggingTests", "count-lines"])
        #expect(targets.first { $0.name == "count-lines" }?.root == "Examples/count-lines")
        #expect(layout.classify("Checks/Extra/E.swift").module == "ExtraTests")
        #expect(ManifestDigest(manifest).isStatic)
    }

    @Test("An append that is conditional at run time, not a target call, or repeats a name is not static",
          arguments: [
              "if ProcessInfo.processInfo.environment[\"X\"] == nil {\n"
                  + "  package.targets.append(.target(name: \"B\"))\n}",
              "package.targets.append(contentsOf: extraTargets)",
              "package.targets.append(makeTarget(\"B\"))",
              "package.targets.append(.target(name: \"Logging\"))",
              "func add() { package.targets.append(.target(name: \"B\")) }",
          ])
    func notStaticAppend(code: String) {
        #expect(SwiftPackageLayout.parse(manifest: Self.package + code).targets == nil)
    }
}
