import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// ID-2 through the inventory and the classifier: a test's identity carries no location, so
/// moving it down the file changes neither its key nor its class.
@Suite("Inserting lines above a test changes no key and no class (ID-2)")
struct IdentityStabilityTests {
    private static let path = "Tests/LibTests/T.swift"
    private static let test = "@Test func t() { #expect(f() == 1) }"

    @Test("ID-2: blank lines and a comment above a test keep its key and leave it Unchanged")
    func linesAbove() throws {
        let head = "\n\n// note\n" + Self.test
        let base = try Self.entry("LibTests/t()", in: Self.test)
        let moved = try Self.entry("LibTests/t()", in: head)
        #expect(base.key == moved.key)
        #expect(moved.span.start == base.span.start + 3)

        let result = RevisionPairFixture.classifyFile(Self.path, base: Self.test, head: head)
        let row = try RevisionPairFixture.row("LibTests/t()", in: result)
        #expect(row.baseKey == row.headKey)
        #expect(row.changeClass == .unchanged)
        #expect(row.supportCauses.isEmpty)
        #expect(row.reasons.isEmpty)
    }

    @Test("ID-2: a new test inserted above another is New, and the one below stays Unchanged")
    func testAbove() throws {
        let head = "@Test func u() {}\n" + Self.test
        let moved = try Self.entry("LibTests/t()", in: head)
        #expect(moved.span.start == 2)

        let result = RevisionPairFixture.classifyFile(Self.path, base: Self.test, head: head)
        let added = try RevisionPairFixture.row("LibTests/u()", in: result)
        #expect(added.changeClass == .new)
        let row = try RevisionPairFixture.row("LibTests/t()", in: result)
        #expect(row.baseKey == row.headKey)
        #expect(row.changeClass == .unchanged)
        #expect(row.supportCauses.isEmpty)
        #expect(row.reasons.isEmpty)
    }

    private static func entry(_ key: String, in source: String) throws -> InventoryEntry {
        let snapshot = SwiftTestInventory.snapshot(of: [SourceFile(path: path, contents: source)])
        return try #require(snapshot.entries.first { $0.key.description == key })
    }
}
