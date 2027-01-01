import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

@Suite("Support-affected over-approximation (CL-2, D7, D9, D10, D11)")
struct SupportAnalysisTests {
    /// Two tests in LedgerTests, one in MoneyTests, unchanged between base and head.
    private static let entries = [
        Fixture.entry("a()"),
        Fixture.entry("b()", suite: ["OtherSuite"]),
        Fixture.entry("m()", module: "MoneyTests"),
    ]

    private func classify(
        baseItems: [SupportItem] = [],
        headItems: [SupportItem] = [],
        baseEntries: [InventoryEntry] = entries,
        headEntries: [InventoryEntry] = entries,
        changedPaths: [ChangedPath] = []
    ) -> ClassificationResult {
        Fixture.classify(
            base: InventorySnapshot(entries: baseEntries, supportItems: baseItems),
            head: InventorySnapshot(entries: headEntries, supportItems: headItems),
            changedPaths: changedPaths
        )
    }

    // MARK: - Helpers (D9)

    @Test("A changed helper marks every test in its module, with the file as cause, and not other modules")
    func helperChange() throws {
        let file = "Tests/LedgerTests/Helpers.swift"
        let result = classify(
            baseItems: [Fixture.item("func makeLedger() { 1 }", file: file, suite: [])],
            headItems: [Fixture.item("func makeLedger() { 2 }", file: file, suite: [])]
        )
        for name in ["a()", "b()"] {
            let row = try #require(result.row(name))
            #expect(row.changeClass == .supportAffected)
            #expect(row.supportCauses == [SupportCause(kind: .helper, path: file)])
        }
        #expect(result.row("m()")?.changeClass == .unchanged)
        #expect(result.row("m()")?.supportCauses.isEmpty == true)
    }

    @Test("Identical support items mark nothing")
    func sameItems() {
        let items = [Fixture.item("var ledger = Ledger()")]
        let result = classify(baseItems: items, headItems: items)
        #expect(result.rows.allSatisfy { $0.changeClass == .unchanged })
    }

    @Test("A helper moved to another file of the same module is not a change")
    func helperMovedBetweenFiles() {
        let result = classify(
            baseItems: [Fixture.item("func helper() {}", file: "Tests/LedgerTests/A.swift")],
            headItems: [Fixture.item("func helper() {}", file: "Tests/LedgerTests/B.swift")]
        )
        #expect(result.rows.allSatisfy { $0.changeClass == .unchanged })
    }

    @Test("A duplicated helper is a change: items compare as a multiset")
    func helperDuplicated() {
        let item = Fixture.item("func helper() {}", file: "Tests/LedgerTests/A.swift")
        let copy = Fixture.item("func helper() {}", file: "Tests/LedgerTests/B.swift")
        let result = classify(baseItems: [item], headItems: [item, copy])
        #expect(result.row("a()")?.supportCauses == [SupportCause(kind: .helper, path: "Tests/LedgerTests/B.swift")])
    }

    @Test("A removed helper is a change, with the base file as cause")
    func helperRemoved() {
        let file = "Tests/LedgerTests/Gone.swift"
        let result = classify(baseItems: [Fixture.item("let fixture = 1", file: file)])
        #expect(result.row("a()")?.supportCauses == [SupportCause(kind: .helper, path: file)])
    }

    @Test("A support change is recorded on a modified row but does not change its class")
    func supportOnModifiedRow() throws {
        let file = "Tests/LedgerTests/Helpers.swift"
        let result = classify(
            baseItems: [Fixture.item("let x = 1", file: file)],
            headItems: [Fixture.item("let x = 2", file: file)],
            baseEntries: [Fixture.entry("a()", body: "one")],
            headEntries: [Fixture.entry("a()", body: "two")]
        )
        let row = try #require(result.row("a()"))
        #expect(row.changeClass == .modifiedStructural)
        #expect(row.supportCauses == [SupportCause(kind: .helper, path: file)])
    }

    @Test("New and Dropped rows carry no support causes")
    func noCausesOnUnmatchedRows() {
        let result = classify(
            baseItems: [Fixture.item("let x = 1")],
            headItems: [Fixture.item("let x = 2")],
            baseEntries: [Fixture.entry("old()")],
            headEntries: [Fixture.entry("fresh()")]
        )
        let causes = result.rows.flatMap(\.supportCauses)
        #expect(causes.isEmpty)
    }

    @Test("A no-longer-discoverable row records its module's causes")
    func causesOnNoLongerDiscoverable() {
        let file = "Tests/LedgerTests/Helpers.swift"
        let result = Fixture.classify(
            base: InventorySnapshot(entries: [Fixture.entry("testFoo", framework: "xctest")]),
            head: InventorySnapshot(undiscovered: [Fixture.undiscovered("foo")]),
            changedPaths: [Fixture.path(file, .testSupport, module: Fixture.module)]
        )
        #expect(result.row("testFoo")?.changeClass == .silenced)
        #expect(result.row("testFoo")?.supportCauses == [SupportCause(kind: .helper, path: file)])
    }

    // MARK: - Suite attributes (D9)

    @Test("Changed suite attributes of a suite on both sides mark the module")
    func suiteAttributesChanged() {
        let result = classify(
            baseItems: [Fixture.item("@Suite", kind: .suiteAttributes)],
            headItems: [Fixture.item("@Suite(.serialized)", kind: .suiteAttributes)]
        )
        #expect(result.row("a()")?.changeClass == .supportAffected)
        #expect(result.row("b()")?.changeClass == .supportAffected)
        #expect(result.row("m()")?.changeClass == .unchanged)
    }

    @Test("Suite attributes of a new suite are ignored")
    func newSuiteAttributesIgnored() {
        let result = classify(
            headItems: [Fixture.item("@Suite(.serialized)", kind: .suiteAttributes, suite: ["BrandNewSuite"])],
            headEntries: Self.entries + [Fixture.entry("fresh()", suite: ["BrandNewSuite"])]
        )
        #expect(result.row("fresh()")?.changeClass == .new)
        #expect(result.rows.filter { $0.changeClass != .new }.allSatisfy { $0.changeClass == .unchanged })
    }

    @Test("Suite attributes of a removed suite are ignored")
    func removedSuiteAttributesIgnored() {
        let result = classify(
            baseItems: [Fixture.item("@Suite(.serialized)", kind: .suiteAttributes, suite: ["GoneSuite"])],
            baseEntries: Self.entries + [Fixture.entry("gone()", suite: ["GoneSuite"])]
        )
        #expect(result.row("gone()")?.changeClass == .dropped)
        #expect(result.row("a()")?.changeClass == .unchanged)
    }

    @Test("A nested suite counts as existing through a test in a deeper suite")
    func nestedSuiteExists() {
        let deep = Fixture.entry("deep()", suite: ["Outer", "Inner"])
        let result = classify(
            baseItems: [Fixture.item("@Suite", kind: .suiteAttributes, suite: ["Outer"])],
            headItems: [Fixture.item("@Suite(.serialized)", kind: .suiteAttributes, suite: ["Outer"])],
            baseEntries: [deep],
            headEntries: [deep]
        )
        #expect(result.row("deep()")?.changeClass == .supportAffected)
    }

    @Test("A new file holding only tests marks nothing")
    func newTestOnlyFile() {
        let fresh = Fixture.entry("fresh()", file: "Tests/LedgerTests/New.swift")
        let result = classify(headEntries: Self.entries + [fresh])
        #expect(result.countsByClass == [.unchanged: 3, .new: 1])
    }

    // MARK: - Paths (D10, IN-6)

    @Test("A changed resource marks its module with cause resource")
    func resourceChange() {
        let path = "Tests/LedgerTests/__Snapshots__/a.png"
        let result = classify(changedPaths: [Fixture.path(path, .resourceOrSnapshot, module: Fixture.module)])
        #expect(result.row("a()")?.supportCauses == [SupportCause(kind: .resource, path: path)])
        #expect(result.row("a()")?.changeClass == .supportAffected)
        #expect(result.row("m()")?.changeClass == .unchanged)
    }

    @Test("A resource without a module marks nothing")
    func resourceWithoutModule() {
        let result = classify(changedPaths: [Fixture.path("docs/a.png", .resourceOrSnapshot)])
        #expect(result.rows.allSatisfy { $0.changeClass == .unchanged })
    }

    @Test("A test-support path with a module marks it with cause helper")
    func testSupportPath() {
        let path = "Tests/LedgerTests/Support/Fixtures.swift"
        let result = classify(changedPaths: [Fixture.path(path, .testSupport, module: Fixture.module)])
        #expect(result.row("a()")?.supportCauses == [SupportCause(kind: .helper, path: path)])
    }

    @Test("Production, test and provider-config paths mark nothing")
    func otherPathClasses() {
        let result = classify(changedPaths: [
            Fixture.path("Sources/Ledger/Ledger.swift", .production, module: "Ledger"),
            Fixture.path("Tests/LedgerTests/A.swift", .test, module: Fixture.module),
            Fixture.path(".td-review.yml", .providerConfig),
        ])
        #expect(result.rows.allSatisfy { $0.changeClass == .unchanged })
    }

    // MARK: - Manifest (D11)

    @Test("A Package.swift change marks every module", arguments: ["Package.swift", "Package@swift-6.2.swift"])
    func manifestChange(path: String) {
        let result = classify(changedPaths: [Fixture.path(path, .manifest)])
        #expect(result.rows.allSatisfy { $0.changeClass == .supportAffected })
        #expect(result.rows.allSatisfy { $0.supportCauses == [SupportCause(kind: .manifest, path: path)] })
    }

    @Test("A manifest change marks modules that have tests only at head")
    func manifestMarksHeadOnlyModules() {
        let fresh = Fixture.entry("moved()", module: "NewTests", body: "same")
        let result = classify(
            baseEntries: [Fixture.entry("moved()", body: "same")],
            headEntries: [fresh],
            changedPaths: [Fixture.path("Package.swift", .manifest)]
        )
        #expect(result.row("moved()")?.changeClass == .supportAffected)
        #expect(result.row("moved()")?.key.module == "NewTests")
    }

    @Test("Package.resolved alone marks nothing", arguments: ["Package.resolved", "Packages/Package.swift.bak"])
    func resolvedMarksNothing(path: String) {
        let result = classify(changedPaths: [Fixture.path(path, .manifest)])
        #expect(result.rows.allSatisfy { $0.changeClass == .unchanged })
    }

    @Test("A file named Package.swift that is not classed manifest marks nothing")
    func packageSwiftOutsideManifestClass() {
        let result = classify(changedPaths: [Fixture.path("Tests/Fixtures/Package.swift", .resourceOrSnapshot)])
        #expect(result.rows.allSatisfy { $0.changeClass == .unchanged })
    }

    // MARK: - Traits (D7)

    @Test("A trait change marks only that test, with cause trait and its head file")
    func traitChange() throws {
        let base = [Fixture.entry("a()", traits: [".tags(.ledger)"]), Fixture.entry("c()")]
        let head = [
            Fixture.entry("a()", file: "Tests/LedgerTests/Moved.swift", traits: [".tags(.money)"]),
            Fixture.entry("c()"),
        ]
        let result = classify(baseEntries: base, headEntries: head)
        let row = try #require(result.row("a()"))
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses == [SupportCause(kind: .trait, path: "Tests/LedgerTests/Moved.swift")])
        #expect(result.row("c()")?.changeClass == .unchanged)
    }

    @Test("Reordered traits are not a change")
    func traitOrder() {
        let result = classify(
            baseEntries: [Fixture.entry("a()", traits: [".serialized", ".tags(.x)"])],
            headEntries: [Fixture.entry("a()", traits: [".tags(.x)", ".serialized"])]
        )
        #expect(result.row("a()")?.changeClass == .unchanged)
    }

    @Test("Causes are deduplicated and sorted")
    func causesSorted() throws {
        let result = classify(
            baseItems: [Fixture.item("let x = 1", file: "Tests/LedgerTests/Z.swift")],
            headItems: [Fixture.item("let x = 2", file: "Tests/LedgerTests/Z.swift")],
            baseEntries: [Fixture.entry("a()", traits: [])],
            headEntries: [Fixture.entry("a()", traits: [".serialized"])],
            changedPaths: [
                Fixture.path("Tests/LedgerTests/b.json", .resourceOrSnapshot, module: Fixture.module),
                Fixture.path("Package.swift", .manifest),
                Fixture.path("Tests/LedgerTests/a.json", .resourceOrSnapshot, module: Fixture.module),
            ]
        )
        let row = try #require(result.row("a()"))
        #expect(row.supportCauses == [
            SupportCause(kind: .helper, path: "Tests/LedgerTests/Z.swift"),
            SupportCause(kind: .manifest, path: "Package.swift"),
            SupportCause(kind: .resource, path: "Tests/LedgerTests/a.json"),
            SupportCause(kind: .resource, path: "Tests/LedgerTests/b.json"),
            SupportCause(kind: .trait, path: "Tests/LedgerTests/LedgerSuite.swift"),
        ])
    }
}
