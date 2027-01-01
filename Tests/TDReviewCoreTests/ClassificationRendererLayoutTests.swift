import Foundation
import TDReviewCore
import Testing

/// D24: the text report's row layout, the shortened IN-6 warning and the same-commit warning.
@Suite("td-review classify report: rows by class, support-affected collapsed per target (D24)")
struct ClassificationRendererLayoutTests {
    private static let header = ClassificationHeader(
        base: String(repeating: "a", count: 40),
        baseSelection: "merge-base of HEAD and main",
        head: String(repeating: "b", count: 40),
        headSelection: "HEAD",
        packagePath: ".",
        toolVersion: "0.1.0-dev",
        profile: "swift",
        profileVersion: "0.2.0-test"
    )

    private static let helper = SupportCause(kind: .helper, path: "Tests/LibTests/Helpers.swift")
    private static let resource = SupportCause(kind: .resource, path: "Tests/LibTests/a.json")
    private static let otherHelper = SupportCause(kind: .helper, path: "Tests/OtherTests/Support.swift")

    private static func row(
        _ name: String,
        _ changeClass: ChangeClass,
        module: String = "LibTests",
        causes: [SupportCause] = []
    ) -> ClassifiedRow {
        let key = TestKey(module: module, suitePath: ["S"], name: name)
        return ClassifiedRow(
            key: key,
            baseKey: changeClass == .new ? nil : key,
            headKey: changeClass == .dropped ? nil : key,
            changeClass: changeClass,
            framework: "swift-testing",
            file: "Tests/\(module)/S.swift",
            match: [.new, .dropped].contains(changeClass) ? nil : TestMatch(method: .key, score: 1, threshold: 1),
            supportCauses: causes
        )
    }

    private static func result(_ rows: [ClassifiedRow], changedPaths: [ChangedPath] = []) -> ClassificationResult {
        let unclassified = ClassificationDisclosures.unclassifiedPaths(in: changedPaths)
        return ClassificationResult(
            rows: rows.sorted { $0.key.description < $1.key.description },
            changedPaths: changedPaths,
            disclosures: [],
            warnings: unclassified.isEmpty ? [] : [ClassificationDisclosures.unclassifiedWarning(unclassified)]
        )
    }

    /// The row section: the lines after the `Tests:` line.
    private static func rowSection(_ result: ClassificationResult, all: Bool) -> [String] {
        let lines = ClassificationRenderer.text(result: result, header: header, all: all)
            .split(separator: "\n")
            .map(String.init)
        return Array(lines.drop { !$0.hasPrefix("Tests:") }.dropFirst())
    }

    @Test("Rows are listed by class, most reviewable first, whatever their key order")
    func classOrder() {
        let shared = [Self.helper]
        let rows = [
            Self.row("a()", .supportAffected, causes: shared),
            Self.row("b()", .new),
            Self.row("c()", .modifiedStructural, causes: shared),
            Self.row("d()", .modifiedInput, causes: shared),
            Self.row("e()", .modifiedAssertive, causes: shared),
            Self.row("f()", .dropped),
            Self.row("g()", .silenced, causes: shared),
            Self.row("h()", .unchanged),
        ]
        let classes = Self.rowSection(Self.result(rows), all: true)
            .filter { !$0.hasPrefix("    ") }
            .compactMap { $0.split(separator: " ").first.map(String.init) }
        #expect(classes == [
            "silenced", "dropped", "modified-assertive", "modified-input", "modified-structural", "new",
            "support-affected", "support-affected", "unchanged",
        ])
    }

    @Test("Support-affected rows collapse to one line per target, with the cause list once")
    func collapsedPerTarget() {
        let rows = (0..<5).map { Self.row("lib\($0)()", .supportAffected, causes: [Self.helper, Self.resource]) }
            + (0..<2).map { index in
                Self.row("other\(index)()", .supportAffected, module: "OtherTests", causes: [Self.otherHelper])
            }
        let section = Self.rowSection(Self.result(rows), all: false)
        #expect(section == [
            "  support-affected  LibTests: 5 tests; causes: 1 helper, 1 resource",
            "    helper    Tests/LibTests/Helpers.swift",
            "    resource  Tests/LibTests/a.json",
            "  support-affected  OtherTests: 2 tests; causes: 1 helper",
            "    helper  Tests/OtherTests/Support.swift",
            "support-affected rows collapsed per test target (--all lists them)",
        ])
    }

    @Test("--all lists each target's support-affected rows after its cause list, without repeating the causes")
    func allListsRowsIndividually() {
        let rows = (0..<2).map { Self.row("lib\($0)()", .supportAffected, causes: [Self.helper, Self.resource]) }
        let section = Self.rowSection(Self.result(rows), all: true)
        #expect(section == [
            "  support-affected  LibTests: 2 tests; causes: 1 helper, 1 resource",
            "    helper    Tests/LibTests/Helpers.swift",
            "    resource  Tests/LibTests/a.json",
            "  support-affected  LibTests.S/lib0()  support: 2 causes listed under LibTests",
            "  support-affected  LibTests.S/lib1()  support: 2 causes listed under LibTests",
        ])
    }

    @Test("A trait cause stays on its row and names its tests in the cause list; target-wide causes are counted")
    func traitCauses() {
        let trait = SupportCause(kind: .trait, path: "Tests/LibTests/S.swift")
        let rows = [
            Self.row("a()", .supportAffected, causes: [Self.helper, trait]),
            Self.row("b()", .supportAffected, causes: [Self.helper]),
            Self.row("c()", .modifiedAssertive, causes: [Self.helper, trait]),
        ]
        let section = Self.rowSection(Self.result(rows), all: false)
        #expect(section.contains(
            "  modified-assertive  LibTests.S/c()  support: trait Tests/LibTests/S.swift, 1 cause listed under LibTests"
        ))
        #expect(section.contains("  support-affected    LibTests: 2 tests; causes: 1 helper, 1 trait"))
        #expect(section.contains("    trait   Tests/LibTests/S.swift  (LibTests.S/a())"))
        #expect(section.contains("    helper  Tests/LibTests/Helpers.swift"))
    }

    @Test("A cause carried by more than three of a target's rows names three of them and counts the rest")
    func manyCarriers() {
        let trait = SupportCause(kind: .trait, path: "Tests/LibTests/S.swift")
        let rows = (0..<5).map { Self.row("t\($0)()", .supportAffected, causes: [trait]) }
            + [Self.row("u()", .supportAffected, causes: [Self.helper])]
        let section = Self.rowSection(Self.result(rows), all: false)
        #expect(section.contains(
            "    trait   Tests/LibTests/S.swift  (LibTests.S/t0(), LibTests.S/t1(), LibTests.S/t2(), … 2 more)"
        ))
    }

    @Test("A modified row in a target with no collapsed rows keeps its causes inline")
    func inlineCausesWithoutGroup() {
        let rows = [Self.row("a()", .modifiedStructural, causes: [Self.helper, Self.resource])]
        let section = Self.rowSection(Self.result(rows), all: false)
        #expect(section == [
            "  modified-structural  LibTests.S/a()  support: helper Tests/LibTests/Helpers.swift, "
                + "resource Tests/LibTests/a.json",
        ])
    }

    @Test("IN-6: the text warning names the first three unclassified paths; the JSON keeps them all")
    func shortenedUnclassifiedWarning() throws {
        let names = ["docs/a.md", "docs/b.md", "docs/c.md", "docs/d.md", "docs/e.md"]
        let paths = names.map { ChangedPath(path: $0, change: .modified, pathClass: .other, module: nil) }
        let result = Self.result([], changedPaths: paths)
        let text = ClassificationRenderer.text(result: result, header: Self.header, all: false)
        #expect(text.contains(
            "\nwarning: 5 changed path(s) not classified (IN-6): docs/a.md, docs/b.md, docs/c.md, "
                + "… (2 more, listed as other under Changed paths)\n"
        ))
        let data = try ClassificationRenderer.json(result: result, header: Self.header)
        let json = try #require(String(bytes: data, encoding: .utf8))
        #expect(json.contains("5 changed path(s) not classified (IN-6): " + names.joined(separator: ", ")))
        #expect(result.warnings == ["5 changed path(s) not classified (IN-6): " + names.joined(separator: ", ")])
    }

    @Test("IN-6: three or fewer unclassified paths are all named in text")
    func shortWarningUnchanged() {
        let paths = ["a", "b", "c"].map { ChangedPath(path: $0, change: .added, pathClass: .other, module: nil) }
        let result = Self.result([], changedPaths: paths)
        let text = ClassificationRenderer.text(result: result, header: Self.header, all: false)
        #expect(text.contains("\nwarning: 3 changed path(s) not classified (IN-6): a, b, c\n"))
    }

    @Test("D8: an unchanged non-static arguments text shows no case delta")
    func noCaseDeltaForUnchangedArguments() throws {
        let entry = ClassificationFixture.entry(
            "r(x:)",
            arguments: ClassificationFixture.countedArguments("Self.cases", count: nil)
        )
        let result = ClassificationFixture.classifyPair(base: entry, head: entry)
        let row = try #require(result.row("r(x:)"))
        #expect(row.caseDelta == nil)
        let text = ClassificationRenderer.text(result: result, header: Self.header, all: true)
        #expect(!text.contains("case delta: not static"))
    }

    @Test("IN-1: base and head at the same commit give a warning; different commits give none")
    func sameCommitWarning() {
        let same = RevisionSelection(
            base: "abc",
            baseSelection: "merge-base of HEAD and main",
            head: "abc",
            headSelection: "HEAD"
        )
        #expect(ClassificationDisclosures.selectionWarnings(same) == [
            ClassificationDisclosures.sameCommit + ClassificationDisclosures.sameCommitHint,
        ])
        let given = RevisionSelection(base: "abc", baseSelection: "given: v1", head: "abc", headSelection: "HEAD")
        #expect(ClassificationDisclosures.selectionWarnings(given) == [ClassificationDisclosures.sameCommit])
        let different = RevisionSelection(base: "abc", baseSelection: "given: v1", head: "def", headSelection: "HEAD")
        #expect(ClassificationDisclosures.selectionWarnings(different).isEmpty)
    }

    @Test("FI-9: the new templates carry no deny-listed phrase")
    func denyList() {
        let trait = SupportCause(kind: .trait, path: "Tests/LibTests/S.swift")
        let rows = (0..<5).map { Self.row("t\($0)()", .supportAffected, causes: [trait, Self.helper]) }
        let paths = (0..<5).map { ChangedPath(path: "d/\($0).md", change: .added, pathClass: .other, module: nil) }
        for all in [false, true] {
            let result = Self.result(rows, changedPaths: paths)
            let text = ClassificationRenderer.text(result: result, header: Self.header, all: all)
            #expect(DenyList.violations(in: text).isEmpty)
        }
        for line in [
            ClassificationDisclosures.sameCommit,
            ClassificationDisclosures.parameterised,
            ClassificationDisclosures.propertyLawsChecks,
        ] {
            #expect(DenyList.violations(in: line).isEmpty, "\(line)")
        }
    }

    @Test("An empty result still prints the header, an empty path list and a zero count")
    func emptyResult() {
        let empty = ClassificationResult(rows: [], changedPaths: [], disclosures: [], warnings: [])
        let text = ClassificationRenderer.text(result: empty, header: Self.header, all: false)
        #expect(text == """
            td-review 0.1.0-dev · profile swift 0.2.0-test
            base: \(Self.header.base) (merge-base of HEAD and main)
            head: \(Self.header.head) (HEAD)
            package: .

            Changed paths (0):

            Tests: 0

            """)
    }

    @Test("The header for a package at the repository root is written as .")
    func headerPackagePath() {
        let selection = RevisionSelection(base: "1", baseSelection: "given: v1", head: "2", headSelection: "HEAD")
        #expect(ClassificationHeader(selection: selection, packagePath: "", toolVersion: "x").packagePath == ".")
        #expect(ClassificationHeader(selection: selection, packagePath: "Pkg", toolVersion: "x").packagePath == "Pkg")
    }
}
