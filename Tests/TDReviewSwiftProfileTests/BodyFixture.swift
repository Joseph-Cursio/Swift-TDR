import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Parses small test fixtures for the fact-extraction and comparator suites.
enum BodyFixture {
    static let module = "LedgerTests"
    static let file = "Tests/LedgerTests/T.swift"

    /// Every entry in `source`, in declaration order.
    static func entries(_ source: String) -> [InventoryEntry] {
        SwiftTestInventory.entries(inSource: source, file: file, module: module)
    }

    /// The single entry `source` declares.
    static func entry(_ source: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> InventoryEntry {
        let all = entries(source)
        try #require(all.count == 1, "expected one test, found \(all.count)", sourceLocation: sourceLocation)
        return try #require(all.first, sourceLocation: sourceLocation)
    }

    /// The entry for a Swift Testing test whose body is `body`.
    static func swiftTesting(
        _ body: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> InventoryEntry {
        try entry("@Test func sample() {\n\(body)\n}", sourceLocation: sourceLocation)
    }

    /// The entry for an XCTest method whose body is `body`.
    static func xctest(_ body: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> InventoryEntry {
        try entry(
            "final class SampleTests: XCTestCase {\nfunc testSample() throws {\n\(body)\n}\n}",
            sourceLocation: sourceLocation
        )
    }

    /// The body facts of a Swift Testing test whose body is `body`.
    static func facts(_ body: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> BodyFacts {
        try swiftTesting(body, sourceLocation: sourceLocation).body
    }

    /// Compares two Swift Testing bodies with ``SwiftBodyComparator``.
    static func compare(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> BodyComparison {
        SwiftBodyComparator().compare(
            base: try swiftTesting(base, sourceLocation: sourceLocation),
            head: try swiftTesting(head, sourceLocation: sourceLocation)
        )
    }

    /// Compares two whole sources that each declare one test.
    static func compareSources(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> BodyComparison {
        SwiftBodyComparator().compare(
            base: try entry(base, sourceLocation: sourceLocation),
            head: try entry(head, sourceLocation: sourceLocation)
        )
    }

    /// Expects an assertive comparison with `direction` and, when given, exactly `reasons`.
    static func expectAssertive(
        _ comparison: BodyComparison,
        _ direction: AssertionDirection,
        reasons: [String]? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(comparison.kind == .assertive, sourceLocation: sourceLocation)
        #expect(comparison.direction == direction, sourceLocation: sourceLocation)
        if let reasons {
            #expect(comparison.reasons == reasons, sourceLocation: sourceLocation)
        }
    }
}
