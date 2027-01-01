import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)
private let pass = Outcome.pass

/// WL-4 (E51): each production hunk with its linked rows, ordered by the most severe linked
/// level; neutral rows counted, groups shown once, caps stated.
@Suite("WL-4: the hunk view")
struct HunkViewTests {
    static let first = Fixture.hunk("Sources/Lib/A.swift", 3, 9)
    static let second = Fixture.hunk("Sources/Lib/B.swift", 1, 2)
    static let third = Fixture.hunk("Sources/Lib/C.swift", 5, 5)

    static func lines(
        _ rows: [MatrixRow], links: [String: [HunkID]], extra: [HunkID] = [], all: Bool = false
    ) throws -> [String] {
        var linkage = Fixture.linkage(links)
        linkage.hunks = (linkage.hunks + extra.map { hunk($0) }).sorted()
        let report = try ReportFixture.report(rows, context: Fixture.context(linkage: linkage))
        return HunkViewRenderer.lines(report, all: all)
    }

    static func hunk(_ id: HunkID, change: ChangedPath.Change = .modified, symbols: HunkSymbols = HunkSymbols())
        -> ProductionHunk {
        ProductionHunk(
            id: id, path: id.path, module: "Lib", change: change,
            spans: HunkSpans(preImage: LineSpan(start: id.start, end: id.end), postImage: nil), symbols: symbols
        )
    }

    @Test("Hunks go by their most severe linked level, then path and line; unlinked hunks come last")
    func order() throws {
        let rows = [
            Fixture.row(.new, [.r01: failA, .r11: pass], name: "n1()"),
            Fixture.row(.unchanged, [.r00: pass, .r11: failA], name: "u2()"),
        ]
        let lines = try Self.lines(rows, links: ["n1()": [Self.first], "u2()": [Self.third]], extra: [Self.second])
        #expect(lines.filter { !$0.hasPrefix(" ") } == ["WHERE TO LOOK", "C.swift:5-5", "A.swift:3-9", "B.swift:1-2"])
        #expect(lines.last == "  behavior  no test row links it")
        #expect(lines[2] == "  behavior  suspicious  U2 LibTests.S/u2()  PASS → FAIL@A  [static]")
        #expect(lines[4] == "  behavior  expected    N1 LibTests.S/n1()  FAIL@A → PASS  [static]")
    }

    @Test("Rows under a hunk follow the table's order, not key order")
    func rowOrder() throws {
        let rows = [
            Fixture.row(.new, [.r01: pass, .r11: pass], name: "a()"),
            Fixture.row(.new, [.r01: failA, .r11: pass], name: "b()"),
            Fixture.row(.unchanged, [.r00: pass, .r11: failA], name: "c()"),
        ]
        let links = ["a()": [Self.first], "b()": [Self.first], "c()": [Self.first]]
        let lines = try Self.lines(rows, links: links)
        let levels = lines.dropFirst(2).map { line in
            line.split(separator: " ").first { $0 != "behavior" }.map(String.init) ?? ""
        }
        #expect(levels == ["suspicious", "note", "expected"])
        #expect(lines.dropFirst(2).map { line in line.contains("S/c()") ? "c" : line.contains("S/a()") ? "a" : "b" }
            == ["c", "a", "b"])
    }

    @Test("Neutral linked rows are counted, not listed; --all lists them and drops the count")
    func neutralRows() throws {
        let rows = [
            Fixture.row(.unchanged, [.r00: pass, .r11: failA], name: "u2()"),
            Fixture.row(.unchanged, [.r00: pass, .r11: pass], name: "h1()"),
            Fixture.row(.unchanged, [.r00: pass, .r11: pass], name: "h2()"),
        ]
        let links = ["u2()": [Self.first], "h1()": [Self.first], "h2()": [Self.first]]
        let lines = try Self.lines(rows, links: links)
        #expect(lines == [
            "WHERE TO LOOK",
            "A.swift:3-9",
            "  behavior  suspicious  U2 LibTests.S/u2()  PASS → FAIL@A  [static]",
            "            neutral     2 rows link it (--all lists them)",
        ])
        let all = try Self.lines(rows, links: links, all: true)
        #expect(all == [
            "WHERE TO LOOK",
            "A.swift:3-9",
            "  behavior  suspicious  U2 LibTests.S/u2()  PASS → FAIL@A  [static]",
            "            neutral     U1 LibTests.S/h1()  PASS → PASS  [static]",
            "            neutral     U1 LibTests.S/h2()  PASS → PASS  [static]",
        ])
        #expect(!all.contains { $0.contains("--all lists them") })
    }

    @Test("A hunk linked only by held rows is ordered by neutral, still ahead of unlinked hunks")
    func neutralOnly() throws {
        let rows = [Fixture.row(.unchanged, [.r00: pass, .r11: pass], name: "h1()")]
        let lines = try Self.lines(rows, links: ["h1()": [Self.second]], extra: [Self.first])
        #expect(lines == [
            "WHERE TO LOOK",
            "B.swift:1-2",
            "  behavior  neutral  1 row links it (--all lists them)",
            "A.swift:3-9",
            "  behavior  no test row links it",
        ])
    }

    @Test("An NZ-1 group linked to one hunk shows once, with +n more; --all lists every member")
    func groups() throws {
        let rows = (0..<30).map { index in
            Fixture.withIssue(
                Fixture.row(.unchanged, [.r00: pass, .r11: .dncUnit], name: "t\(String(format: "%02d", index))()"),
                .r11, "cannot find 'f' in scope"
            )
        }
        let links = Dictionary(uniqueKeysWithValues: rows.map { ($0.key.name, [Self.first]) })
        let report = try ReportFixture.report(rows, context: Fixture.context(linkage: Fixture.linkage(links)))
        #expect(report.findings?.groups.count == 1)
        let lines = HunkViewRenderer.lines(report, all: false)
        #expect(lines.count == 3)
        #expect(lines[2].contains("LibTests.S/t00() +29 more"))
        #expect(HunkViewRenderer.lines(report, all: true).count == 32)
    }

    @Test("More than rowCap lines under one hunk: the rest are counted (--all)")
    func rowCap() {
        let rows = (0..<12).map { index in
            var row = Fixture.row(.unchanged, [.r00: pass, .r11: failA], name: "u\(String(format: "%02d", index))()")
            var finding = Finding(rule: .u02, level: .suspicious, title: "Regression", whyFlagged: "", whyBenign: "")
            finding.evidence = [EvidenceCell(arm: .r00, outcome: "PASS"), EvidenceCell(arm: .r11, outcome: "FAIL@A")]
            row.verdict = RowVerdict(findings: [finding], primary: .u02, links: [Fixture.link(Self.first)])
            return (row: row, methods: Set(["static"]))
        }
        let entry = HunkView.entry(Self.hunk(Self.first), linked: rows, all: false)
        #expect(entry.rows.count == HunkView.rowCap)
        #expect(entry.hidden == 2)
        #expect(entry.rows.first?.lead.key.name == "u00()")
        let lines = HunkViewRenderer.behaviorLines(entry, width: 10)
        // Aligned under the rows' rule column: 12 for the label, the level column, 2 between.
        #expect(lines.last == String(repeating: " ", count: 12 + 10 + 2) + "+2 more linked rows (--all)")
        #expect(HunkView.entry(Self.hunk(Self.first), linked: rows, all: true).rows.count == 12)
    }

    @Test("NZ-2's cap applies to hunks: 55 hunks show 50, then the rest are counted")
    func hunkCap() throws {
        let ids = (1...55).map { Fixture.hunk("Sources/Lib/F\(String(format: "%02d", $0)).swift", 1, 1) }
        var linkage = Fixture.linkage([:])
        linkage.hunks = ids.map { Self.hunk($0) }
        let report = try ReportFixture.report([], context: Fixture.context(linkage: linkage))
        let lines = HunkViewRenderer.lines(report, all: false)
        #expect(lines.filter { $0.hasSuffix(".swift:1-1") }.count == 50)
        #expect(lines.last == "… 5 more hunks (--all)")
        #expect(HunkViewRenderer.lines(report, all: true).filter { $0.hasSuffix(".swift:1-1") }.count == 55)
    }

    @Test("X3's diagnostic hunks link the dropped row with [diagnostic]")
    func diagnostic() throws {
        let rows = [Fixture.row(.dropped, [.r00: pass, .r10: .dncUnit], name: "x()")]
        let linkage = Fixture.linkage([:], diagnostics: ["x()": [Self.first]])
        let report = try ReportFixture.report(rows, context: Fixture.context(linkage: linkage))
        #expect(report.rows.first?.verdict?.primary == .x03)
        let lines = HunkViewRenderer.lines(report, all: false)
        #expect(lines.count == 3)
        #expect(lines[2].hasPrefix("  behavior  "))
        #expect(lines[2].contains("X3 LibTests.S/x()"))
        #expect(lines[2].hasSuffix("[diagnostic]"))
    }

    @Test("A gated row reads its reason, not a rule and cells")
    func gatedRow() throws {
        let rows = [Fixture.row(.unchanged, [.r00: pass, .r11: .flaky(failures: 2, runs: 3)], name: "f()")]
        let lines = try Self.lines(rows, links: ["f()": [Self.first]])
        #expect(lines[2] == "  behavior  indeterminate  LibTests.S/f()  R11 FLAKY(2/3)  [static]")
    }

    @Test("Without linkage, or with no production hunks, the section says so; without findings it is absent")
    func emptyStates() throws {
        let rows = [Fixture.row(.unchanged, [.r00: pass, .r11: failA], name: "u()")]
        let notBuilt = try ReportFixture.report(rows)
        #expect(HunkViewRenderer.lines(notBuilt, all: false) == [
            "WHERE TO LOOK", "  static linkage not built (not run)",
        ])
        let empty = try ReportFixture.report(rows, context: Fixture.context(linkage: Fixture.linkage([:])))
        #expect(HunkViewRenderer.lines(empty, all: false) == ["WHERE TO LOOK", "  no production hunks"])
        var plain = notBuilt
        plain.findings = nil
        #expect(HunkViewRenderer.lines(plain, all: false).isEmpty)
    }

    @Test("The header names the hunk's symbols (head side, else base), at most three, and a whole-file change")
    func header() {
        let symbol = { (name: String) in
            ChangedSymbol(name: name, container: nil, display: "\(name)()", kind: "function")
        }
        let short: (String) -> String = { $0.split(separator: "/").last.map(String.init) ?? $0 }
        let four = HunkSymbols(head: ["a", "b", "c", "d"].map(symbol))
        #expect(HunkViewRenderer.header(Self.hunk(Self.first, symbols: four), shortPath: short)
            == "A.swift:3-9  a() (new function), b() (new function), c() (new function) +1 more")
        let removed = HunkID(path: "Sources/Lib/A.swift", start: 30, end: 31, removed: true)
        let baseOnly = Self.hunk(removed, symbols: HunkSymbols(base: [symbol("gone")]))
        #expect(HunkViewRenderer.header(baseOnly, shortPath: short) == "A.swift:30-31 (removed)  gone()")
        #expect(HunkViewRenderer.header(Self.hunk(Self.first, change: .added), shortPath: short)
            == "A.swift:3-9  (new file)")
        #expect(HunkViewRenderer.header(Self.hunk(Self.first, change: .deleted), shortPath: short)
            == "A.swift:3-9  (file deleted)")
        // Both sides: the head side's names, and a head symbol the base lacks is marked new.
        let renamed = HunkSymbols(base: [symbol("old"), symbol("kept")], head: [symbol("kept"), symbol("fresh")])
        #expect(HunkViewRenderer.header(Self.hunk(Self.first, symbols: renamed), shortPath: short)
            == "A.swift:3-9  fresh() (new function), kept()")
        // Overloads share a display name and show once; `+n more` counts distinct names.
        let overloads = HunkSymbols(
            base: ["a", "b", "c", "d"].map(symbol),
            head: ["a", "a", "b", "c", "d"].map(symbol)
        )
        #expect(HunkViewRenderer.header(Self.hunk(Self.first, symbols: overloads), shortPath: short)
            == "A.swift:3-9  a(), b(), c() +1 more")
        // A whole new file marks the file, not each symbol.
        let added = Self.hunk(Self.first, change: .added, symbols: HunkSymbols(head: [symbol("fresh")]))
        #expect(HunkViewRenderer.header(added, shortPath: short) == "A.swift:3-9  fresh()  (new file)")
    }

    @Test("Cells: old code's → new code's, two arms a side joined by /, one side named by arm")
    func transition() {
        let cell = { (arm: Arm, outcome: String) in EvidenceCell(arm: arm, outcome: outcome) }
        #expect(HunkViewRenderer.transition([cell(.r00, "PASS"), cell(.r11, "FAIL@A")]) == "PASS → FAIL@A")
        #expect(HunkViewRenderer.transition([
            cell(.r00, "PASS"), cell(.r01, "FAIL@A"), cell(.r10, "PASS"), cell(.r11, "PASS"),
        ]) == "PASS / FAIL@A → PASS / PASS")
        #expect(HunkViewRenderer.transition([cell(.r11, "FAIL@A")]) == "R11 FAIL@A")
        #expect(HunkViewRenderer.transition([]).isEmpty)
    }

    @Test("FI-9: the hunk view and lead lines pass the deny list")
    func denyList() throws {
        let rows = [
            Fixture.row(.unchanged, [.r00: pass, .r11: pass], name: "h()"),
            Fixture.row(.new, [.r01: pass, .r11: pass], name: "n()"),
        ]
        let held = try Self.lines(rows, links: ["h()": [Self.first]], extra: [Self.second])
        let text = (held + [LeadOrder(rows: [], baseBroken: false).line, LeadOrder(rows: [], baseBroken: true).line])
            .joined(separator: "\n")
        #expect(DenyList.violations(in: text).isEmpty, "\(DenyList.violations(in: text))")
    }
}
