import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E130: which `test*` methods XCTest runs, and what a pull request does that keeps it from running one.
@Suite("SW-12, E130: the test methods XCTest runs")
struct XCTestDiscoveryTests {
    /// Every method is named for what XCTest does with it.
    private static let source = """
        import XCTest

        typealias Nothing = Void
        typealias Nested = (Nothing)
        typealias Gone<Value> = Swift.Void
        typealias Loop = Loops.Loop
        enum Loops { typealias Loop = Int }
        typealias Fault = any Error
        typealias Failure = Fault
        struct Oops: Error {}

        class ShapeTests: XCTestCase {
            func testRunsPlain() {}
            public func testRunsPublic() {}
            package func testRunsPackage() {}
            final func testRunsFinal() {}
            func testRunsThrowing() async throws {}
            func testRunsAnyError() throws(any Error) {}
            func testRunsError() throws(Error) {}
            func testRunsErrorAlias() throws(Fault) {}
            func testRunsVoid() -> Void {}
            func testRunsSwiftVoid() -> Swift.Void {}
            func testRunsUnit() -> () {}
            func testRunsNestedVoid() -> (Void) {}
            func testRunsVoidAlias() -> Nothing {}
            func testRunsAliasOfAlias() -> Nested {}
            func testRunsQualifiedAlias() -> LibTests.Nothing {}
            func testRunsGenericAlias() -> Gone<Int> {}
            func testRunsOddSpacing() -> Swift . /* c */ Void {}
            func testRunsErrorInParentheses() throws((any  Error)) {}
            func testRunsErrorAliasOfAlias() throws(Failure) {}
            func testRunsNever() -> Never { fatalError() }
            #if canImport(ObjectiveC)
            @objc
            #endif
            private func testRunsObjcInCondition() {}
            @objc(testRunsRenamed) func testRunsRenamed() {}
            @objc private func testRunsObjcPrivate() {}
            @objc fileprivate func testRunsObjcFileprivate() {}
            @available(*, unavailable) func testRunsUnavailable() {}

            private func testSkipsPrivate() {}
            fileprivate func testSkipsFileprivate() {}
            nonisolated private func testSkipsNonisolatedPrivate() {}
            @MainActor private func testSkipsMainActorPrivate() async {}
            @nonobjc func testSkipsNonobjc() {}
            func testSkipsInt() -> Int { 1 }
            @objc func testSkipsObjcInt() -> Int { 1 }
            func testSkipsTuple() -> (Int, Int) { (1, 2) }
            func testSkipsOptionalVoid() -> Void? { nil }
            func testSkipsVoids() -> (Nothing, Nothing) { ((), ()) }
            func testSkipsClosure() -> () -> Void { {} }
            func testSkipsAliasOfInt() -> Loop { 1 }
            func testSkipsThrowingNever() throws -> Never { fatalError() }
            func testSkipsAsyncNever() async -> Never { fatalError() }
            @objc(check) func testSkipsObjcName() {}
            func testSkipsThrowingInt() async throws -> Int { 1 }
            func testSkipsGeneric<Value>() -> Value? { nil }
            func testSkipsTypedError() throws(Oops) {}
            func testSkipsThrowsNever() throws(Never) {}
        }

        extension ShapeTests {
            func testRunsInExtension() {}
            private func testSkipsPrivateInExtension() {}
        }

        private extension ShapeTests {
            func testSkipsInPrivateExtension() {}
            internal func testRunsInternalInPrivateExtension() {}
            @objc func testRunsObjcInPrivateExtension() {}
        }

        @objc private extension ShapeTests {
            func testRunsInObjcPrivateExtension() {}
        }

        @nonobjc extension ShapeTests {
            func testSkipsInNonobjcExtension() {}
            @objc func testRunsObjcInNonobjcExtension() {}
        }

        private class OverridingTests: ShapeTests {
            fileprivate override func testRunsPlain() {}
        }
        """

    private static func snapshot(_ source: String) -> InventorySnapshot {
        SwiftTestInventory.snapshot(of: [SourceFile(path: "Tests/LibTests/T.swift", contents: source)])
    }

    private static func names(_ keys: [TestKey], in suite: String) -> [String] {
        keys.filter { $0.suitePath == [suite] }.map(\.name).sorted()
    }

    /// The names in ``source`` that start with `prefix`.
    private static func declared(_ prefix: String) -> [String] {
        Set(source.matches(of: /func (test\w+)/).map { String($0.1) }.filter { $0.hasPrefix(prefix) }).sorted()
    }

    @Test("Each method that XCTest runs is a test, and every other is a function that only looks like one (D6)")
    func shapes() {
        let found = Self.snapshot(Self.source)
        #expect(Self.names(found.entries.map(\.key), in: "ShapeTests") == Self.declared("testRuns"))
        #expect(Self.names(found.undiscovered.map(\.key), in: "ShapeTests") == Self.declared("testSkips"))
        // The subclass inherits the tests, and no other method.
        #expect(Self.names(found.entries.map(\.key), in: "OverridingTests") == Self.declared("testRuns"))
    }

    @Test(
        "The same methods as the installed XCTest lists (TD_REVIEW_E2E=1)",
        .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1")
    )
    func installedXCTest() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", """
            // swift-tools-version:6.0
            import PackageDescription
            let package = Package(name: "P", targets: [.testTarget(name: "LibTests")], swiftLanguageModes: [.v5])
            """)
        try fixture.write("Tests/LibTests/T.swift", Self.source)
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", "test", "list", "--package-path", fixture.root.path]
        process.standardOutput = output
        try process.run()
        let text = String(bytes: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        let listed = text.split(separator: "\n").filter { $0.hasPrefix("LibTests.ShapeTests/") }
        #expect(listed.map { String($0.split(separator: "/")[1]) }.sorted() == Self.declared("testRuns"), "\(text)")
    }

    private static func method(_ declaration: String) -> String {
        "import XCTest\nclass BaseTests: XCTestCase { \(declaration) { XCTAssertEqual(1, 1) } }\n"
            + "final class LeafTests: BaseTests { func testOwn() { XCTAssertEqual(2, 2) } }\n"
    }

    private static func classes(_ base: String, _ head: String) throws -> [String: ChangeClass] {
        let file = "Tests/LibTests/T.swift"
        return try SilencedAcrossFilesTests.classes(base: [file: method(base)], head: [file: method(head)])
    }

    @Test("A test that XCTest no longer runs is silenced", arguments: [
        "private func testOne()", "fileprivate func testOne()", "@nonobjc func testOne()",
        "func testOne() throws(Oops)",
    ])
    func silenced(_ head: String) throws {
        let classes = try Self.classes("func testOne()", head)
        #expect(classes["LibTests.BaseTests/testOne"] == .silenced)
        #expect(classes["LibTests.LeafTests/testOne"] == .dropped)
    }

    @Test("One that XCTest starts to run is new, and one it runs at neither commit has no row")
    func otherWay() throws {
        let begins = try Self.classes("private func testOne()", "func testOne()")
        #expect(begins["LibTests.BaseTests/testOne"] == .new)
        #expect(begins["LibTests.LeafTests/testOne"] == .new)
        let never = try Self.classes("private func testOne()", "private func testOne()")
        #expect(never == ["LibTests.LeafTests/testOwn": .unchanged])
    }

    @Test("@objc keeps a private method a test")
    func objcKeeps() throws {
        #expect(try Self.classes("func testOne()", "@objc private func testOne()")["LibTests.BaseTests/testOne"]
            == .unchanged)
    }
}
