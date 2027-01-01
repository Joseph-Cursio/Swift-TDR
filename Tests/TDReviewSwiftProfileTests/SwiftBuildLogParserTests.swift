import Foundation
@testable import TDReviewSwiftProfile
import Testing

/// SW-11: reading Swift 6.4 build logs (`Probes/HybridProbe/Captures/swift-6.4`).
@Suite("Build logs: located, macro-expansion, link and unlocated errors (SW-11)")
struct SwiftBuildLogParserTests {
    private static let root = "/private/tmp/revid-hybrid-probe/pkg"
    private static let captures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Probes/HybridProbe/Captures/swift-6.4", isDirectory: true)

    private static func read(_ name: String) throws -> BuildLogReading {
        let log = try String(contentsOf: captures.appendingPathComponent("\(name).log"), encoding: .utf8)
        return SwiftBuildLogParser.read(log, paths: PackagePaths(root: root))
    }

    @Test("A located error is package-relative; snippet echoes and the SwiftCompile job line are skipped")
    func located() throws {
        let reading = try Self.read("10-three-files")
        #expect(reading.errors.map(\.path) == ["Tests/SwiftTests/Helpers.swift"])
        #expect(reading.errors.first?.line == 4)
        #expect(reading.errors.first?.isInPackage == true)
        #expect(reading.unlocated.isEmpty)
        #expect(!reading.hasLinkError)
    }

    @Test("Errors in @Test arguments carry the real file's location and are deduplicated")
    func macroArguments() throws {
        let reading = try Self.read("31-macro-cases-sb")
        let places = reading.errors.map { "\($0.path):\($0.line)" }
        #expect(places.first == "Tests/SwiftTests/MacroCases.swift:16")
        #expect(Set(places).count == places.count || reading.errors.count == Set(reading.errors).count)
        #expect(places.allSatisfy { $0.hasPrefix("Tests/SwiftTests/") })
    }

    @Test("A macro-expansion error is charged to the line its origin note names, colours removed")
    func macroExpansion() throws {
        let reading = try Self.read("64-nested-sb-color")
        #expect(reading.errors.contains { $0.path == "Tests/SwiftTests/Nested.swift" && $0.line == 6 })
        #expect(reading.errors.contains { $0.path == "Tests/SwiftTests/Nested.swift" && $0.line == 10 })
        #expect(!reading.errors.contains { $0.path.hasPrefix("macro expansion") })
    }

    @Test("A link failure is recognised and the linker's prefixed error is not a located one")
    func link() throws {
        let reading = try Self.read("link-sb-round1")
        #expect(reading.hasLinkError)
        #expect(reading.errors.isEmpty)
    }

    @Test("A macro error without its origin note is unlocated; [#Group] moves out of the message")
    func unlocatedAndGroup() {
        let log = """
            macro expansion #expect:1:2: error: something broke
            /p/Tests/T/A.swift:3:4: error: 'old()' is deprecated [#DeprecatedDeclaration]
            error: filename "A.swift" used twice
            error: Build failed
            """
        let reading = SwiftBuildLogParser.read(log, paths: PackagePaths(root: "/p"))
        #expect(reading.unlocated == ["macro expansion #expect: something broke", "filename \"A.swift\" used twice"])
        #expect(reading.errors.first?.message == "'old()' is deprecated")
        #expect(reading.errors.first?.group == "DeprecatedDeclaration")
    }
}
