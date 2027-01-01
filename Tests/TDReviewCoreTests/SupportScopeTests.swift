import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

/// CL-2, SW-14: `--support-scope callgraph` narrows Support-affected to the rows whose context
/// members reach the change; the target-wide default is unchanged (E79).
@Suite("Support scope: target by default, callgraph narrowed by context members (CL-2, SW-14)")
struct SupportScopeTests {
    private static let helperFile = "Tests/LedgerTests/Helpers.swift"

    /// `a()` reaches `makeLedger` and names `ledger.json`; `b()` reaches neither.
    private static let entries = [
        entry("a()", members: [
            ContextMember.declaration(suitePath: [], name: "makeLedger"), ContextMember.resource("ledger.json"),
        ]),
        entry("b()", members: [ContextMember.declaration(suitePath: ["LedgerSuite"], name: "ledger")]),
    ]

    private static func entry(_ name: String, members: [String]) -> InventoryEntry {
        var entry = Fixture.entry(name)
        entry.contextMembers = members.sorted()
        return entry
    }

    private static func helper(_ text: String, names: [String] = ["makeLedger"]) -> SupportItem {
        SupportItem(
            module: Fixture.module, file: helperFile, kind: .declaration, suitePath: [], text: text, names: names
        )
    }

    private func classify(
        _ scope: SupportScope,
        baseItems: [SupportItem] = [],
        headItems: [SupportItem] = [],
        changedPaths: [ChangedPath] = []
    ) -> ClassificationResult {
        ChangeClassifier(comparator: FakeComparator()).classify(
            base: InventorySnapshot(entries: Self.entries, supportItems: baseItems),
            head: InventorySnapshot(entries: Self.entries, supportItems: headItems),
            changedPaths: changedPaths,
            supportScope: scope
        )
    }

    @Test("A changed helper: the default marks every test of the target; callgraph only its caller, flagged narrowed")
    func helperNarrowed() throws {
        let base = [Self.helper("func makeLedger ( ) { 1 }")]
        let head = [Self.helper("func makeLedger ( ) { 2 }")]
        let cause = SupportCause(kind: .helper, path: Self.helperFile)

        let wide = classify(.target, baseItems: base, headItems: head)
        #expect(wide.row("a()")?.changeClass == .supportAffected)
        #expect(wide.row("b()")?.changeClass == .supportAffected)
        #expect(wide.rows.allSatisfy { !$0.flags.contains(.narrowed) })
        #expect(wide.disclosures.contains(ClassificationDisclosures.supportScope))

        let narrow = classify(.callgraph, baseItems: base, headItems: head)
        let caller = try #require(narrow.row("a()"))
        #expect(caller.changeClass == .supportAffected)
        #expect(caller.supportCauses == [cause])
        #expect(!caller.flags.contains(.narrowed))
        let other = try #require(narrow.row("b()"))
        #expect(other.changeClass == .unchanged)
        #expect(other.supportCauses.isEmpty)
        #expect(other.flags.contains(.narrowed))
        #expect(narrow.disclosures.contains(ClassificationDisclosures.supportScopeNarrowed))
        #expect(narrow.disclosures.contains { $0.contains("narrowed") })
        #expect(!narrow.disclosures.contains(ClassificationDisclosures.supportScope))
    }

    @Test("A suite member reaches only the rows that list it")
    func suiteMember() {
        let item = { (text: String) in
            SupportItem(
                module: Fixture.module, file: "Tests/LedgerTests/LedgerSuite.swift", kind: .declaration,
                suitePath: ["LedgerSuite"], text: text, names: ["ledger"]
            )
        }
        let result = classify(.callgraph, baseItems: [item("var ledger = 1")], headItems: [item("var ledger = 2")])
        #expect(result.row("a()")?.changeClass == .unchanged)
        #expect(result.row("b()")?.changeClass == .supportAffected)
    }

    @Test("A Package.swift change still marks every test under callgraph, without the flag")
    func manifestStaysWide() {
        let result = classify(.callgraph, changedPaths: [Fixture.path("Package.swift", .manifest)])
        for row in result.rows {
            #expect(row.changeClass == .supportAffected)
            #expect(row.supportCauses == [SupportCause(kind: .manifest, path: "Package.swift")])
            #expect(!row.flags.contains(.narrowed))
        }
    }

    @Test("A test-support target path still marks every dependent test under callgraph")
    func testSupportStaysWide() {
        var path = Fixture.path("Sources/TestKit/Fixtures.swift", .testSupport, module: "TestKit")
        path.dependentTestModules = [Fixture.module]
        let result = classify(.callgraph, changedPaths: [path])
        #expect(result.rows.allSatisfy { $0.changeClass == .supportAffected })
    }

    @Test("An item that declares no name still marks every test under callgraph")
    func namelessStaysWide() {
        let result = classify(
            .callgraph,
            baseItems: [Self.helper("print ( 1 )", names: [])],
            headItems: [Self.helper("print ( 2 )", names: [])]
        )
        #expect(result.rows.allSatisfy { $0.changeClass == .supportAffected })
    }

    @Test("A resource named by literal marks only its reader; one no test names marks the whole target")
    func resources() {
        let json = Fixture.path("Tests/LedgerTests/ledger.json", .resourceOrSnapshot, module: "LedgerTests")
        let named = classify(.callgraph, changedPaths: [json])
        #expect(named.row("a()")?.changeClass == .supportAffected)
        #expect(named.row("b()")?.changeClass == .unchanged)
        #expect(named.row("b()")?.flags.contains(.narrowed) == true)

        let snapshot = Fixture.path("Tests/LedgerTests/__Snapshots__/b.png", .resourceOrSnapshot, module: "LedgerTests")
        let unnamed = classify(.callgraph, changedPaths: [snapshot])
        #expect(unnamed.rows.allSatisfy { $0.changeClass == .supportAffected })
    }

    @Test("A computed-name reader keeps a resource cause that another test names by literal (E79)")
    func computedNameReader() throws {
        let readers = [
            Self.entry("literal()", members: [ContextMember.resource("data.json")]),
            Self.entry("viaHelper()", members: [
                ContextMember.declaration(suitePath: [], name: "load"), ContextMember.anyResource,
            ]),
            Self.entry("other()", members: [ContextMember.declaration(suitePath: [], name: "unrelated")]),
        ]
        let data = Fixture.path("Tests/LedgerTests/Fixtures/data.json", .resourceOrSnapshot, module: "LedgerTests")
        let result = ChangeClassifier(comparator: FakeComparator()).classify(
            base: InventorySnapshot(entries: readers, supportItems: []),
            head: InventorySnapshot(entries: readers, supportItems: []),
            changedPaths: [data],
            supportScope: .callgraph
        )
        let cause = SupportCause(kind: .resource, path: data.path)
        let literal = try #require(result.row("literal()"))
        #expect(literal.supportCauses == [cause])
        let viaHelper = try #require(result.row("viaHelper()"))
        #expect(viaHelper.changeClass == .supportAffected)
        #expect(viaHelper.supportCauses == [cause])
        #expect(!viaHelper.flags.contains(.narrowed))
        let other = try #require(result.row("other()"))
        #expect(other.changeClass == .unchanged)
        #expect(other.flags.contains(.narrowed))

        // With only computed-name readers no test names the file, so it stays target-wide.
        let computedOnly = ChangeClassifier(comparator: FakeComparator()).classify(
            base: InventorySnapshot(entries: Array(readers.dropFirst()), supportItems: []),
            head: InventorySnapshot(entries: Array(readers.dropFirst()), supportItems: []),
            changedPaths: [data],
            supportScope: .callgraph
        )
        #expect(computedOnly.rows.allSatisfy { $0.changeClass == .supportAffected })
    }

    @Test("Resource literals match by file name, or by stem when the literal has no extension")
    func resourceMatching() {
        #expect(ContextMember.resourceMember("resource:ledger.json", names: "Tests/T/Fixtures/ledger.json"))
        #expect(ContextMember.resourceMember("resource:ledger", names: "Tests/T/ledger.json"))
        #expect(ContextMember.resourceMember("resource:Fixtures/ledger.json", names: "Tests/T/Fixtures/ledger.json"))
        #expect(!ContextMember.resourceMember("resource:ledger.txt", names: "Tests/T/ledger.json"))
        #expect(!ContextMember.resourceMember("decl:ledger", names: "Tests/T/ledger.json"))
        #expect(!ContextMember.resourceMember(ContextMember.anyResource, names: "Tests/T/ledger.json"))
        #expect(ContextMember.resourceMember(ContextMember.anyResource, mayRead: "Tests/T/ledger.json"))
        #expect(!ContextMember.resourceMember("resource:ledger.txt", mayRead: "Tests/T/ledger.json"))
    }

    @Test("The narrowed header line passes the deny list (FI-9)")
    func denyList() {
        for line in SupportScope.allCases.map(ClassificationDisclosures.supportScope(for:)) {
            #expect(DenyList.violations(in: line).isEmpty, "\(line)")
        }
    }
}
