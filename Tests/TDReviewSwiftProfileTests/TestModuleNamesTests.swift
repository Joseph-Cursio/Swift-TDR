import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-5, E119: a test target whose name is not a Swift identifier, between its rows and its runners.
@Suite("Test targets whose module has another name (SW-5, E119)")
struct TestModuleNamesTests {
    private static let target = "My-LibTests"
    private static let names = TestModuleNames(targets: [target, "Other"])

    /// The expected names are `swift package describe --type json`'s `c99name` at 6.4.4.
    @Test("The module name is SwiftPM's", arguments: [
        ("LibTests", "LibTests"), ("iOS-BLE-Tests", "iOS_BLE_Tests"), ("My Lib.Tests", "My_Lib_Tests"),
        ("a+b", "a_b"), ("$Tests", "_Tests"), ("-Lead", "_Lead"), ("__9ok", "__9ok"),
        ("9Lives", "_Lives"), ("9-9Tests", "__9Tests"), ("\u{663}Tests", "_Tests"),
        ("Caf\u{E9}-Tests", "Caf\u{E9}_Tests"), ("e\u{301}Tests", "e_Tests"), ("\u{300}Tests", "_Tests"),
        ("\u{65E5}\u{672C}Tests", "\u{65E5}\u{672C}Tests"), ("\u{3A9}Tests", "\u{3A9}Tests"),
        ("\u{AA}\u{BA}\u{B7}Tests", "\u{AA}\u{BA}\u{B7}Tests"), ("A\u{B2}Tests", "A_Tests"),
        ("na\u{EF}ve\u{2014}dash", "na\u{EF}ve_dash"), ("x\u{1F600}Tests", "x_Tests"),
        // Letters C99's table lacks (#35), then characters it has though Unicode allows none of them in an identifier
        // or counts them as no decimal digit.
        ("\u{1E9E}Tests", "_Tests"), ("Ia\u{219}iTests", "Ia_iTests"), ("\u{3400}Tests", "_Tests"),
        ("x\u{309B}", "x\u{309B}"), ("x\u{F2A}", "x\u{F2A}"), ("\u{F2A}x", "_x"),
    ])
    func moduleName(target: String, module: String) {
        let found = TestModuleNames.module(ofTarget: target)
        #expect(Array(found.unicodeScalars) == Array(module.unicodeScalars))
        #expect(TestModuleNames.module(ofTarget: found) == found)
    }

    /// Every character but NUL, `/` and `\`, 8,000 to a name, which starts with a letter. Runs SwiftPM, so it runs only
    /// with `TD_REVIEW_E2E=1`.
    @Test(
        "The module name is the installed SwiftPM's for every character (TD_REVIEW_E2E=1)",
        .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1")
    )
    func everyCharacter() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "td-review-c99-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appending(path: "T"), withIntermediateDirectories: true)
        try Data("import Testing\n".utf8).write(to: root.appending(path: "T/T.swift"))
        for start in stride(from: UInt32(1), to: 0x30000, by: 8_000) {
            let range = start...min(start + 7_999, 0x2FFFF)
            var name = "x"
            let scalars = range.compactMap(Unicode.Scalar.init)
            name.unicodeScalars.append(contentsOf: scalars.filter { $0 != "/" && $0 != "\\" })
            guard name != "x" else { continue }
            let described = try Self.describedModule(in: root, scalars: range)
            #expect(described.name.unicodeScalars.elementsEqual(name.unicodeScalars))
            let found = Array(TestModuleNames.module(ofTarget: name).unicodeScalars)
            let expected = Array(described.module.unicodeScalars)
            try #require(found.count == expected.count)
            let wrong = zip(name.unicodeScalars, zip(found, expected)).filter { $1.0 != $1.1 }
            #expect(wrong.isEmpty, "\(wrong.map { String($0.0.value, radix: 16) }.prefix(20))")
        }
    }

    /// The name and module `swift package describe` prints for a target named `x` and then `scalars`.
    private static func describedModule(
        in root: URL, scalars: ClosedRange<UInt32>
    ) throws -> (name: String, module: String) {
        let manifest = """
            // swift-tools-version: 6.0
            import PackageDescription
            var name = "x"
            for value in UInt32(\(scalars.lowerBound))...\(scalars.upperBound) where value != 0x2F && value != 0x5C {
                if let scalar = Unicode.Scalar(value) { name.unicodeScalars.append(scalar) }
            }
            let package = Package(name: "P", targets: [.testTarget(name: name, path: "T")])
            """
        try Data(manifest.utf8).write(to: root.appending(path: "Package.swift"))
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", "package", "describe", "--type", "json"]
        process.currentDirectoryURL = root
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let described = try #require((json["targets"] as? [[String: Any]])?.first)
        return (try #require(described["name"] as? String), try #require(described["c99name"] as? String))
    }

    @Test("A runner's module becomes its target's name; a target already named so keeps its own")
    func targetName() {
        let key = { (module: String) in TestKey(module: module, suitePath: ["S"], name: "t()") }
        #expect(Self.names.key(key("My_LibTests")) == key(Self.target))
        #expect(Self.names.key(key("Other")) == key("Other"))
        #expect(Self.names.key(key("Unknown")) == key("Unknown"))
        let both = TestModuleNames(targets: ["A-B", "A_B"])
        #expect(both.key(key("A_B")) == key("A_B"))
    }

    @Test("Filters and a pending inventory entry name the module")
    func filters() {
        let key = TestKey(module: Self.target, suitePath: ["S"], name: "t()")
        #expect(SwiftTestFilter.swiftTesting(key) == #"^My_LibTests\.S/t\(\)"#)
        let method = TestKey(module: Self.target, suitePath: ["K"], name: "testX")
        #expect(SwiftTestFilter.xctest(method) == #"^My_LibTests\.K/testX$"#)
        let pending = PendingTest(Self.entry(key))
        #expect(pending.runnerID == "My_LibTests.S/t()")
        #expect(pending.key == key)
    }

    private static func entry(_ key: TestKey, lines: ClosedRange<Int> = 1...9) -> InventoryEntry {
        InventoryEntry(
            key: key, file: "Tests/My-LibTests/S.swift",
            span: LineSpan(start: lines.lowerBound, end: lines.upperBound), framework: "swift-testing", bodyHash: "h"
        )
    }

    private static func locator(_ key: TestKey) -> FailureSiteLocator {
        let file = "Tests/My-LibTests/S.swift"
        return FailureSiteLocator(
            entries: [entry(key)], setupSpans: [:], fileIDs: FileIDIndex(testFiles: [file: target])
        )
    }

    @Test("XCTest's results carry the target's name, and a #fileID path in the module finds the test file")
    func xctest() throws {
        let key = TestKey(module: Self.target, suitePath: ["K"], name: "testX")
        var reader = XCTestResultReader(packageRoot: "/w", locator: Self.locator(key), dialect: .darwin)
        reader.modules = Self.names
        let xunit = #"<testsuites><testsuite><testcase classname="My_LibTests.K" name="testX">"#
            + #"<failure message="failure"></failure></testcase></testsuite></testsuites>"#
        let console = """
            My_LibTests/S.swift:4: error: -[My_LibTests.K testX] : XCTAssertTrue failed
            Test Case '-[My_LibTests.K testX]' failed (0.089 seconds).
            """
        let test = try #require(try reader.read(xunit: Data(xunit.utf8), console: console).tests.first)
        #expect(test.key == key)
        #expect(test.outcome == .fail(site: .assertion))
        #expect(test.cell?.issues.first?.location == IssueLocation(path: "Tests/My-LibTests/S.swift", line: 4))
    }

    @Test("Swift Testing's results carry the target's name and the declaration's line, with no warning")
    func swiftTesting() throws {
        let key = TestKey(module: Self.target, suitePath: ["S"], name: "t()")
        let lines = SyntheticStream.process(
            records: [SyntheticStream.function("t()", line: 3)],
            events: ["testStarted", "testEnded"].map { SyntheticStream.event($0, SyntheticStream.id("t()", line: 3)) }
        )
        let stream = lines.map { line in
            line
                .replacingOccurrences(of: "Tests/LibTests/LibTests.swift", with: "Tests/My-LibTests/S.swift")
                .replacingOccurrences(of: "LibTests.S/", with: "My_LibTests.S/")
        }
        let reader = try SwiftTestingStreamReader(
            version: "6.4", packageRoot: SyntheticStream.root, locator: Self.locator(key), modules: Self.names
        )
        let reading = try reader.read(SyntheticStream.data(stream))
        #expect(reading.tests.map(\.key) == [key])
        #expect(reading.tests.first?.line == 3)
        #expect(reading.processes.map(\.modules) == [[Self.target]])
        #expect(reading.warnings.isEmpty)
    }
}
