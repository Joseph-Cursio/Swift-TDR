@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E119, #34: links, groups and cross-row facts of rows that share a key, each read for its own row.
@Suite("Findings of rows that share a key: own links, own group, own partner (E119, WL-1, NZ-1, E46)")
struct SharedKeyFindingsTests {
    private static let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 4)

    /// A row of `k()` declared on `lines`, at each revision its class has it.
    private static func row(
        _ changeClass: ChangeClass, _ lines: ClosedRange<Int>, _ cells: [Arm: Outcome], facts: RowFacts = RowFacts()
    ) -> MatrixRow {
        var row = Fixture.row(changeClass, cells, name: "k()", facts: facts)
        let span = LineSpan(start: lines.lowerBound, end: lines.upperBound)
        row.baseTest = row.baseKey.map { TestDeclaration(key: $0, span: span, namesakes: 2, twins: 2) }
        row.headTest = row.headKey.map { TestDeclaration(key: $0, span: span, namesakes: 2, twins: 2) }
        return row
    }

    private static func linkage(
        _ links: [(MatrixRow, HunkID)], diagnostics: [(MatrixRow, [HunkID])] = []
    ) -> LinkageReport {
        LinkageReport(
            state: .built,
            rows: links.map { row, hunk in
                RowHunkLinks(row: row.identity, links: [Fixture.link(hunk)], changeClass: row.changeClass)
            },
            diagnostics: diagnostics.map { RowDiagnosticHunks(row: $0.0.identity, hunks: $0.1) },
            moduleReach: ModuleReach(reach: ["LibTests": ["Lib"]])
        )
    }

    @Test("WL-1: of two Unchanged rows with one key, only the one whose body names the change links it")
    func links() throws {
        let holds = Self.row(.unchanged, 3...3, [.r00: .pass, .r11: .pass])
        let breaks = Self.row(.unchanged, 4...4, [.r00: .pass, .r11: failA])
        let context = Fixture.context(linkage: Self.linkage([(breaks, Self.hunk)]))
        for rows in [[holds, breaks], [breaks, holds]] {
            let outcome = try Fixture.evaluate(rows, context: context)
            let verdicts = Dictionary(uniqueKeysWithValues: outcome.rows.map { ($0.identity, $0.verdict) })
            #expect(verdicts[holds.identity]??.links.isEmpty == true)
            #expect(verdicts[breaks.identity]??.links.map(\.hunk) == [Self.hunk])
            #expect(verdicts[breaks.identity]??.primaryFinding.whereToLook == [.hunk(Self.hunk, .static)])
        }
    }

    @Test("NZ-1: a row that holds is not in the group of the failing row it shares its key and class with")
    func groups() throws {
        let holds = Self.row(.unchanged, 3...3, [.r00: .pass, .r11: .pass])
        let breaks = Fixture.withIssue(Self.row(.unchanged, 4...4, [.r00: .pass, .r11: failA]), .r11, "no")
        let other = Fixture.withIssue(Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "z()"), .r11, "no")
        let outcome = try Fixture.evaluate([holds, breaks, other])
        let group = try #require(outcome.report.groups.first)
        #expect(outcome.report.groups.count == 1)
        #expect(group.members.map(\.row) == [breaks.identity, other.identity])
        #expect(outcome.rows.map { $0.verdict?.group } == [nil, group.id, group.id])
    }

    @Test("NZ-1: two failing rows with one key are two members, in line order whatever the rows' order")
    func groupOfTwins() throws {
        let twins = [3...3, 4...4].map { lines in
            Fixture.withIssue(Self.row(.unchanged, lines, [.r00: .pass, .r11: failA]), .r11, "no")
        }
        for rows in [twins, twins.reversed()] {
            let groups = try Fixture.evaluate(rows).report.groups
            #expect(groups.map { $0.members.map(\.row) } == [twins.map(\.identity)])
        }
    }

    @Test("E46: a matched overload that shares the dropped row's key and hunk is no split partner: X1")
    func matchedOverload() throws {
        let split = RowFacts(links: [RowLink(kind: .possibleSplit, target: Fixture.key("k()"))])
        let dropped = Self.row(.dropped, 5...5, [.r00: .pass, .r10: failA], facts: split)
        let new = Self.row(.new, 5...5, [.r01: .pass, .r11: .pass], facts: split)
        let matched = Self.row(.unchanged, 4...4, [.r00: .pass, .r11: .pass])
        func verdict(_ linked: [MatrixRow]) throws -> RowVerdict {
            let linkage = Self.linkage(linked.map { ($0, Self.hunk) })
            let outcome = try Fixture.evaluate([dropped, new, matched], context: Fixture.context(linkage: linkage))
            return try #require(outcome.rows.first?.verdict)
        }
        #expect(try verdict([dropped, matched]).primary == .x01)
        #expect(try verdict([dropped, new]).primary == .x1r)
    }

    @Test("E46: of two New rows with the partner's key, only the one on the linked lines is the partner")
    func partnerByLines() throws {
        let partner = LineSpan(start: 5, end: 5)
        let split = RowFacts(links: [
            RowLink(kind: .possibleSplit, target: Fixture.key("k()"), targetSpans: [partner]),
        ])
        let dropped = Fixture.row(.dropped, [.r00: .pass, .r10: failA], name: "gone()", facts: split)
        let copy = Self.row(.new, 5...5, [.r01: .pass, .r11: .pass])
        let unrelated = Self.row(.new, 6...6, [.r01: .pass, .r11: .pass])
        func rule(linked: MatrixRow) throws -> RuleID? {
            let linkage = Self.linkage([(dropped, Self.hunk), (linked, Self.hunk)])
            let outcome = try Fixture.evaluate([dropped, copy, unrelated], context: Fixture.context(linkage: linkage))
            return outcome.rows.first?.verdict?.primary
        }
        #expect(try rule(linked: unrelated) == .x01)
        #expect(try rule(linked: copy) == .x1r)
    }

    @Test("E46: a New row that demonstrates the change replaces the dropped row it shares its key with")
    func replacement() throws {
        let dropped = Self.row(.dropped, 5...5, [.r00: .pass, .r10: failA])
        let new = Self.row(.new, 5...5, [.r01: failA, .r11: .pass])
        let context = Fixture.context(linkage: Self.linkage([(dropped, Self.hunk), (new, Self.hunk)]))
        let verdict = try #require(try Fixture.evaluate([dropped, new], context: context).rows.first?.verdict)
        #expect(verdict.primary == .x1r)
        #expect(verdict.primaryFinding.links.replacement == [Fixture.key("k()")])
    }

    @Test("X3: each dropped row with the key is raised by its own diagnostics")
    func diagnostics() throws {
        let named = Self.row(.dropped, 3...3, [.r00: .pass, .r10: .dncUnit])
        let silent = Self.row(.dropped, 4...4, [.r00: .pass, .r10: .dncUnit])
        let linkage = Self.linkage([], diagnostics: [(named, [Self.hunk]), (silent, [])])
        let outcome = try Fixture.evaluate([named, silent], context: Fixture.context(linkage: linkage))
        #expect(outcome.rows.map { $0.verdict?.primary } == [.x03, .x03])
        let levels = outcome.rows.map { $0.verdict?.level }
        #expect(levels[0] != levels[1])
        #expect(levels[1] == .note)
    }

    @Test("A row whose lines are not known is any row of its key; otherwise lines must agree")
    func matching() {
        let key = Fixture.key("k()")
        let first = RowIdentity(key: key, baseSpan: LineSpan(start: 3, end: 3))
        let second = RowIdentity(key: key, baseSpan: LineSpan(start: 4, end: 4))
        #expect(first.matches(first))
        #expect(!first.matches(second))
        #expect(first.matches(RowIdentity(key: key)) && RowIdentity(key: key).matches(second))
        #expect(!first.matches(RowIdentity(key: Fixture.key("z()"))))
        #expect([second, first].sorted() == [first, second])
        #expect(!(second < first))
    }
}
