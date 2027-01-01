import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

/// D9 (revised): support items that no test present on both sides can reach mark nothing.
@Suite("Support items out of reach: types missing at the other revision, private items of one-side files (D9)")
struct SupportItemReachTests {
    /// Two unchanged tests in LedgerSuite (Tests/LedgerTests/LedgerSuite.swift).
    private static let entries = [Fixture.entry("a()"), Fixture.entry("b()")]
    private static let newFile = "Tests/LedgerTests/NewTests.swift"

    private func classify(
        baseItems: [SupportItem] = [],
        headItems: [SupportItem] = [],
        baseEntries: [InventoryEntry] = entries,
        headEntries: [InventoryEntry] = entries
    ) -> ClassificationResult {
        Fixture.classify(
            base: InventorySnapshot(entries: baseEntries, supportItems: baseItems),
            head: InventorySnapshot(entries: headEntries, supportItems: headItems)
        )
    }

    private func existingRowsUnmarked(_ result: ClassificationResult) -> Bool {
        ["a()", "b()"].allSatisfy { name in
            result.row(name)?.changeClass == .unchanged && result.row(name)?.supportCauses.isEmpty == true
        }
    }

    private func existingRowsMarked(_ result: ClassificationResult, by file: String) -> Bool {
        ["a()", "b()"].allSatisfy { name in
            result.row(name)?.changeClass == .supportAffected
                && result.row(name)?.supportCauses == [SupportCause(kind: .helper, path: file)]
        }
    }

    @Test("A new file whose new suite has a private helper marks no existing test")
    func newSuitePrivateHelper() {
        let result = classify(
            headItems: [
                Fixture.item("private func twice ( ) -> Int { 2 }", file: Self.newFile, suite: ["NewTests"]),
            ],
            headEntries: Self.entries + [Fixture.entry("doubles()", suite: ["NewTests"], file: Self.newFile)]
        )
        #expect(result.row("doubles()")?.changeClass == .new)
        #expect(existingRowsUnmarked(result))
    }

    @Test("An internal item in a type with no declaration at the other revision is ignored, both ways")
    func typeMissingAtOtherRevision() {
        let added = classify(
            headItems: [Fixture.item("func helper ( ) { }", file: Self.newFile, suite: ["NewTests"])],
            headEntries: Self.entries + [Fixture.entry("fresh()", suite: ["NewTests"], file: Self.newFile)]
        )
        #expect(existingRowsUnmarked(added))

        let removed = classify(
            baseItems: [Fixture.item("var sut = Sut ( )", file: Self.newFile, suite: ["GoneTests"])],
            baseEntries: Self.entries + [Fixture.entry("gone()", suite: ["GoneTests"], file: Self.newFile)]
        )
        #expect(removed.row("gone()")?.changeClass == .dropped)
        #expect(existingRowsUnmarked(removed))
    }

    @Test("A helper added in an extension of a type that holds no tests still marks the target")
    func extensionOfTypeWithoutTests() {
        // `extension JSONSerialization { static func object(…) }`, new at head and called by
        // existing tests: the type holds no tests, so absence at base does not put it out of reach.
        let added = classify(
            headItems: [Fixture.item("static func object ( ) { }", file: Self.newFile, suite: ["JSONSerialization"])]
        )
        #expect(existingRowsMarked(added, by: Self.newFile))

        // A fixture type that exists only at head (no tests in it) still counts too.
        let fixtureType = classify(
            headItems: [Fixture.item("static func make ( ) { }", file: Self.newFile, suite: ["LedgerFixture"])]
        )
        #expect(existingRowsMarked(fixtureType, by: Self.newFile))
    }

    @Test("An item added to a type present at both revisions still marks the target, in any file")
    func itemInSharedType() {
        let item = Fixture.item("func helper ( ) { }", file: Self.newFile, suite: ["LedgerSuite"])
        let result = classify(headItems: [item])
        #expect(existingRowsMarked(result, by: Self.newFile))
    }

    @Test("A file-scope private helper in a new file marks nothing; an internal one marks the target")
    func fileScopeItemsInNewFile() {
        func fileScope(_ text: String) -> [SupportItem] {
            [Fixture.item(text, file: Self.newFile, suite: [])]
        }
        #expect(existingRowsUnmarked(classify(headItems: fileScope("private func make ( ) -> Int { 1 }"))))
        #expect(existingRowsUnmarked(classify(headItems: fileScope("fileprivate let seed = 3"))))
        let internalResult = classify(headItems: fileScope("func make ( ) -> Int { 1 }"))
        #expect(existingRowsMarked(internalResult, by: Self.newFile))
    }

    @Test("A private member of an existing suite, in an extension in a new file, marks nothing")
    func privateExtensionMemberInNewFile() {
        let item = Fixture.item("private func helper ( ) { }", file: Self.newFile, suite: ["LedgerSuite"])
        let result = classify(headItems: [item])
        #expect(existingRowsUnmarked(result))
    }

    @Test("Leading modifiers, attributes and #if clauses are read; private(set) is not private",
          arguments: [
              ("@ MainActor private func a ( ) { }", false),
              ("static private func a ( ) { }", false),
              ("nonisolated ( unsafe ) private var a = 1", false),
              ("@ available ( iOS 13 , * ) fileprivate func a ( ) { }", false),
              ("#if os ( macOS ) private func a ( ) { }", false),
              ("#if DEBUG #else private let a = 1", false),
              ("private ( set ) var a = 1", true),
              ("func a ( ) { let private = 1 }", true),
              ("let a = \" private \"", true),
          ])
    func modifierReading(text: String, marks: Bool) {
        let result = classify(headItems: [Fixture.item(text, file: Self.newFile, suite: [])])
        #expect(existingRowsMarked(result, by: Self.newFile) == marks)
        #expect(existingRowsUnmarked(result) == !marks)
    }

    @Test("A changed private helper in a file present at both revisions marks the target")
    func privateHelperInExistingFile() {
        let file = "Tests/LedgerTests/LedgerSuite.swift"
        let result = classify(
            baseItems: [Fixture.item("private func make ( ) -> Int { 1 }", file: file, suite: [])],
            headItems: [Fixture.item("private func make ( ) -> Int { 2 }", file: file, suite: [])]
        )
        #expect(existingRowsMarked(result, by: file))
    }

    @Test("A private helper of tests that moved with their file still counts")
    func privateHelperInMovedFile() {
        let oldFile = "Tests/LedgerTests/Old.swift"
        let movedFile = "Tests/LedgerTests/Moved.swift"
        let result = classify(
            baseItems: [Fixture.item("private func make ( ) -> Int { 1 }", file: oldFile, suite: [])],
            headItems: [Fixture.item("private func make ( ) -> Int { 2 }", file: movedFile, suite: [])],
            baseEntries: [Fixture.entry("a()", file: oldFile), Fixture.entry("b()", file: oldFile)],
            headEntries: [Fixture.entry("a()", file: movedFile), Fixture.entry("b()", file: movedFile)]
        )
        #expect(result.row("a()")?.changeClass == .supportAffected)
        #expect(result.row("a()")?.supportCauses == [
            SupportCause(kind: .helper, path: movedFile),
            SupportCause(kind: .helper, path: oldFile),
        ])
    }

    /// `check()` is weakened in a file moved from Old.swift to Moved.swift; `extra` is added at head beside it.
    private func moved(base: InventoryEntry, head: InventoryEntry, extra: InventoryEntry?) -> ClassificationResult {
        classify(
            baseItems: [Fixture.item("private func check ( ) { strict }", file: base.file, suite: [])],
            headItems: [Fixture.item("private func check ( ) { loose }", file: head.file, suite: [])],
            baseEntries: [base], headEntries: [head] + (extra.map { [$0] } ?? [])
        )
    }

    @Test("A moved test's private helper counts when another file gains a test with its name, or it was renamed (#39)")
    func privateHelperOfMatchedTest() throws {
        let (oldFile, movedFile) = ("Tests/LedgerTests/Old.swift", "Tests/LedgerTests/Moved.swift")
        let base = Fixture.entry("a()", file: oldFile, body: "same")
        let extra = Fixture.entry("a()", file: "Tests/LedgerTests/Extra.swift", body: "other")
        let causes = [movedFile, oldFile].map { SupportCause(kind: .helper, path: $0) }
        for (name, added) in [("a()", extra), ("renamed()", nil)] {
            let head = Fixture.entry(name, file: movedFile, body: "same")
            let row = try #require(moved(base: base, head: head, extra: added).rows.first { $0.baseKey != nil })
            #expect(row.headKey?.name == name && row.file == movedFile)
            #expect(row.changeClass == .supportAffected)
            #expect(row.supportCauses == causes)
        }
        // Edited and moved beside a namesake, it is Dropped and New, so no test at both sides reaches the helper.
        let edited = moved(base: base, head: Fixture.entry("a()", file: movedFile, body: "edited"), extra: extra)
        #expect(edited.rows.allSatisfy { [.dropped, .new].contains($0.changeClass) })
    }

    private static let strict = "private func check ( ) { strict }"
    private static let loose = "private func check ( ) { loose }"

    @Test("A test file moved to another target marks nothing there, unless its private helper changed (D2, #39, #41)")
    func privateHelperMovedToAnotherTarget() {
        let (oldFile, movedFile) = ("Tests/LedgerTests/P.swift", "Tests/OtherTests/P.swift")
        for (text, marked) in [(Self.strict, false), (Self.loose, true)] {
            let result = classify(
                baseItems: [Fixture.item(Self.strict, file: oldFile, suite: [])],
                headItems: [Fixture.item(text, module: "OtherTests", file: movedFile, suite: [])],
                baseEntries: Self.entries + [Fixture.entry("moves()", file: oldFile, body: "moves")],
                headEntries: Self.entries
                    + [Fixture.entry("moves()", module: "OtherTests", file: movedFile, body: "moves")]
            )
            let row = result.rows.first { $0.file == movedFile }
            #expect(row?.changeClass == (marked ? .supportAffected : .unchanged))
            #expect(existingRowsUnmarked(result))
        }
    }

    @Test("A new file with a copy of the private helper marks nothing, unless a test came from a file without it")
    func privateHelperCopiedToNewFile() {
        let files = ["P", "Q", "N"].map { "Tests/LedgerTests/\($0).swift" }
        let kept = zip([Self.loose, Self.strict], files).map { Fixture.item($0, file: $1, suite: []) }
        for fromBoth in [false, true] {
            let sources = [files[0], fromBoth ? files[1] : files[0]]
            let result = classify(
                baseItems: kept, headItems: kept + [Fixture.item(Self.loose, file: files[2], suite: [])],
                baseEntries: Self.entries + zip(["one()", "two()"], sources).map { name, file in
                    Fixture.entry(name, file: file, body: name)
                },
                headEntries: Self.entries + ["one()", "two()"].map { Fixture.entry($0, file: files[2], body: $0) }
            )
            #expect(existingRowsUnmarked(result) == !fromBoth)
            #expect(result.row("two()")?.changeClass == (fromBoth ? .supportAffected : .unchanged))
        }
    }

    @Test("A private helper moved with an unchanged internal helper of the same file still counts")
    func privateHelperAnchoredByInternalItem() {
        let oldFile = "Tests/LedgerTests/Fixtures.swift"
        let movedFile = "Tests/LedgerTests/Support/Fixtures.swift"
        let shared = "func fixture ( ) -> Ledger { Ledger ( seed : seed ) }"
        let result = classify(
            baseItems: [
                Fixture.item(shared, file: oldFile, suite: []),
                Fixture.item("private let seed = 1", file: oldFile, suite: []),
            ],
            headItems: [
                Fixture.item(shared, file: movedFile, suite: []),
                Fixture.item("private let seed = 2", file: movedFile, suite: []),
            ]
        )
        #expect(result.row("a()")?.changeClass == .supportAffected)
    }
}
