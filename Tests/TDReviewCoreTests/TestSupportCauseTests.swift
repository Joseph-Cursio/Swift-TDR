import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

@Suite("SW-10 test-support targets and silencing-trait changes as support (D7, D19)")
struct TestSupportCauseTests {
    /// Tests in LedgerTests and MoneyTests, unchanged between base and head.
    private static let entries = [
        Fixture.entry("a()"),
        Fixture.entry("m()", module: "MoneyTests"),
        Fixture.entry("o()", module: "OtherTests"),
    ]

    private static func classify(changedPaths: [ChangedPath]) -> ClassificationResult {
        Fixture.classify(
            base: InventorySnapshot(entries: entries),
            head: InventorySnapshot(entries: entries),
            changedPaths: changedPaths
        )
    }

    // MARK: - SW-10 (D19)

    @Test("D19: a test-support path marks every dependent test module with cause helper, and no other")
    func dependentTestModules() throws {
        let path = "Sources/TestKit/Builders.swift"
        let result = Self.classify(changedPaths: [
            ChangedPath(
                path: path,
                change: .modified,
                pathClass: .testSupport,
                module: "TestKit",
                dependentTestModules: ["LedgerTests", "MoneyTests"]
            ),
        ])
        for name in ["a()", "m()"] {
            let row = try #require(result.row(name))
            #expect(row.changeClass == .supportAffected)
            #expect(row.supportCauses == [SupportCause(kind: .helper, path: path)])
        }
        #expect(result.row("o()")?.changeClass == .unchanged)
        #expect(result.row("o()")?.supportCauses.isEmpty == true)
    }

    @Test("D19: a test-support path also marks its own module when that module has tests")
    func ownModuleWithTests() {
        let path = "Tests/LedgerTests/Support/Fixtures.swift"
        let result = Self.classify(changedPaths: [
            ChangedPath(
                path: path,
                change: .added,
                pathClass: .testSupport,
                module: "LedgerTests",
                dependentTestModules: ["MoneyTests"]
            ),
        ])
        #expect(result.row("a()")?.supportCauses == [SupportCause(kind: .helper, path: path)])
        #expect(result.row("m()")?.supportCauses == [SupportCause(kind: .helper, path: path)])
        #expect(result.row("o()")?.changeClass == .unchanged)
    }

    @Test("D19: a test-support path with no dependent test modules marks nothing")
    func noDependents() {
        let result = Self.classify(changedPaths: [
            ChangedPath(
                path: "Sources/TestKit/Unused.swift",
                change: .deleted,
                pathClass: .testSupport,
                module: "TestKit"
            ),
        ])
        #expect(result.rows.allSatisfy { $0.changeClass == .unchanged && $0.supportCauses.isEmpty })
    }

    // MARK: - Silencing traits are traits (D7, finding 9)

    @Test("Finding 9: a changed .enabled(if:) condition is Support-affected with cause trait, not Silenced")
    func changedEnabledCondition() throws {
        let result = Fixture.classifyPair(
            base: Fixture.entry("t()", traits: [".enabled(if: true)"], markers: ["enabled-if"]),
            head: Fixture.entry("t()", traits: [".enabled(if: false)"], markers: ["enabled-if"])
        )
        let row = try #require(result.row("t()"))
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses == [SupportCause(kind: .trait, path: "Tests/LedgerTests/LedgerSuite.swift")])
        #expect(row.silenceMarkers.isEmpty)
    }

    @Test("Finding 9: a removed .disabled is Support-affected with cause trait (D4: removal is not Silenced)")
    func removedDisabled() throws {
        let result = Fixture.classifyPair(
            base: Fixture.entry("t()", traits: [".disabled(\"x\")"], markers: ["disabled"]),
            head: Fixture.entry("t()")
        )
        let row = try #require(result.row("t()"))
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses.map(\.kind) == [.trait])
    }

    @Test("An added .disabled is Silenced and still records the trait cause (D3)")
    func addedDisabled() throws {
        let result = Fixture.classifyPair(
            base: Fixture.entry("t()"),
            head: Fixture.entry("t()", traits: [".disabled"], markers: ["disabled"])
        )
        let row = try #require(result.row("t()"))
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["disabled"])
        #expect(row.supportCauses.map(\.kind) == [.trait])
    }
}
