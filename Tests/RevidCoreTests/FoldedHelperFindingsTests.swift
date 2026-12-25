@testable import RevidCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)
private let failOutside = Outcome.fail(site: .outside)

/// E106: what folding an assertion helper changes in the findings. swift-numerics 352's cells read
/// M3 once its helpers fold (they read S3, most-suspicious, as support), and a helper loosened to
/// mask a regression reads M4 (suspicious), one level below S3: the level drop E106 records.
@Suite("Assertion helpers in the findings (E106)")
struct FoldedHelperFindingsTests {
    private static let helperCause = SupportCause(
        kind: .helper,
        path: "Tests/ComplexTests/ElementaryFunctionTests.swift"
    )

    @Test("352's cells: folded, the row reads M3 (verify); as support it read S3 (most-suspicious)")
    func numerics352() throws {
        let folded = Fixture.row(
            .modifiedAssertive, [.r00: .pass, .r10: failA, .r01: failA, .r11: .pass],
            framework: "xctest", facts: RowFacts(direction: .changed, flags: [.foldedHelper])
        )
        let support = Fixture.row(
            .supportAffected, [.r00: .pass, .r10: failOutside, .r01: failOutside, .r11: .pass],
            framework: "xctest", facts: RowFacts(supportCauses: [Self.helperCause])
        )
        let foldedVerdict = try Fixture.verdict(folded)
        #expect(foldedVerdict.primary == .m03)
        #expect(foldedVerdict.level == .verify)
        #expect(!foldedVerdict.findings.contains { $0.rule == .s03 })
        let supportVerdict = try Fixture.verdict(support)
        #expect(supportVerdict.primary == .s03)
        #expect(supportVerdict.level == .mostSuspicious)
    }

    @Test("A helper loosened to mask a regression: folded it reads M4 (suspicious), as support S3")
    func maskedRegressionLevelDrop() throws {
        let cells: [Arm: Outcome] = [.r00: .pass, .r10: failA, .r01: .pass, .r11: .pass]
        let folded = Fixture.row(
            .modifiedAssertive, cells, facts: RowFacts(direction: .looser, flags: [.foldedHelper])
        )
        let support = Fixture.row(.supportAffected, cells, facts: RowFacts(supportCauses: [Self.helperCause]))
        let foldedVerdict = try Fixture.verdict(folded)
        #expect(foldedVerdict.primary == .m04)
        #expect(foldedVerdict.level == .suspicious)
        #expect(try Fixture.verdict(support).primary == .s03)
    }

    @Test("WL-1: a changed helper in another file is the first place to look, before the linked hunk")
    func whereToLook() throws {
        let file = "Tests/LibTests/S+Checks.swift"
        let hunk = Fixture.hunk("Sources/Lib/L.swift", 1, 1)
        let row = Fixture.row(
            .modifiedAssertive, [.r00: .pass, .r10: failA, .r01: .pass, .r11: .pass],
            facts: RowFacts(direction: .looser, flags: [.foldedHelper], changedHelperFiles: [file])
        )
        let context = Fixture.context(linkage: Fixture.linkage(["t()": [hunk]]))
        let linked = try #require(try Fixture.evaluate([row], context: context).rows.first)
        #expect(linked.verdict?.primaryFinding.whereToLook == [.helperFile(file), .hunk(hunk, .static)])
        #expect(FindingTableRenderer.whereText(.row(linked)) { $0 }
            == "\(file) [helper], Sources/Lib/L.swift:1-1 [static]")
        #expect(MarkdownFindingTable.whereText(.row(linked)) { $0 }
            == "`\(file)` [helper], `Sources/Lib/L.swift:1-1` [static]")
        #expect(DenyList.violations(in: WhereToLook.helperFile(file).text { $0 }).isEmpty)
        let unlinked = try Fixture.verdict(row, context: Fixture.context(linkage: Fixture.linkage([:])))
        #expect(unlinked.primaryFinding.whereToLook == [.helperFile(file), .noChangedSymbolReferenced])
    }

    @Test("NZ-1: a group names every member's changed helper file, whoever leads, then the shared hunk")
    func groupPlaces() throws {
        let hunk = Fixture.hunk("Sources/Lib/L.swift", 1, 1)
        func line(_ files: [[String]]) throws -> String {
            let rows = files.enumerated().map { index, paths in
                Fixture.row(
                    .modifiedAssertive, [.r00: .pass, .r10: .pass, .r01: .pass, .r11: .pass], name: "t\(index)()",
                    facts: RowFacts(direction: .changed, changedHelperFiles: paths)
                )
            }
            let links = Dictionary(uniqueKeysWithValues: files.indices.map { ("t\($0)()", [hunk]) })
            let report = try ReportFixture.report(rows, context: Fixture.context(linkage: Fixture.linkage(links)))
            #expect(report.findings?.groups.count == 1)
            return try #require(FindingTableRenderer.lines(report, all: false).last)
        }
        #expect(try line([["T/A.swift"], ["T/B.swift"]])
            .hasSuffix("  A.swift [helper], B.swift [helper], L.swift:1-1 [static]"))
        #expect(try line([[], ["T/B.swift"]]).hasSuffix("  B.swift [helper], L.swift:1-1 [static]"))
        #expect(try line([["T/A.swift", "T/B.swift"], ["T/C.swift", "T/D.swift", "T/E.swift"]])
            .hasSuffix("  A.swift [helper], B.swift [helper], C.swift [helper], L.swift:1-1 [static] +2 more"))
        // RP-3: two files of one name are told apart.
        #expect(try line([["T/A/Checks.swift"], ["T/B/Checks.swift"]])
            .hasSuffix("  A/Checks.swift [helper], B/Checks.swift [helper], L.swift:1-1 [static]"))
    }

    @Test("A group whose findings name no place names no helper's file either")
    func groupWithoutPlaces() throws {
        let rows = ["A.swift", "B.swift"].map { file in
            Fixture.row(
                .modifiedAssertive, [.r00: .pass, .r10: .pass, .r01: .pass, .r11: .infra(raw: nil)],
                name: "\(file.prefix(1))()",
                facts: RowFacts(direction: .changed, changedHelperFiles: [file])
            )
        }
        let report = try ReportFixture.report(rows)
        #expect(report.findings?.groups.count == 1)
        for text in [MatrixRenderer.text(report, all: false), MarkdownComment.render(report)] {
            #expect(!text.contains("[helper]"))
        }
    }

    @Test("X1r: the replacement stands beside the hunk it covers, not beside the helper's file")
    func replacementPlace() throws {
        let hunk = Fixture.hunk("Sources/Lib/L.swift", 2, 2)
        let silenced = Fixture.row(
            .silenced, [.r00: .pass, .r10: failA], name: "old()",
            facts: RowFacts(silenceMarkers: ["with-known-issue"], changedHelperFiles: ["C.swift"])
        )
        let new = Fixture.row(.new, [.r01: failA, .r11: .pass], name: "new()")
        let context = Fixture.context(linkage: Fixture.linkage(["old()": [hunk], "new()": [hunk]]))
        let rows = try Fixture.evaluate([silenced, new], context: context).rows
        let row = try #require(rows.first { $0.key.name == "old()" })
        #expect(row.verdict?.primaryFinding.links.replacement.isEmpty == false)
        let text = FindingTableRenderer.whereText(.row(row)) { $0 }
        #expect(text.hasPrefix("C.swift [helper], Sources/Lib/L.swift:2-2 [static] ↔ "))
        #expect(text.hasSuffix("new()"))
    }

    @Test("X3 keeps the changed helper's file before what its diagnostics name", arguments: [
        (Fixture.linkage([:], diagnostics: ["old()": [Fixture.hunk("L.swift", 1, 3)]]), "L.swift:1-3 [diagnostic]"),
        (Fixture.linkage([:], diagnostics: ["old()": []]), "diagnostics name no changed symbol"),
    ])
    func diagnosticPlace(linkage: LinkageReport, place: String) throws {
        let row = Fixture.row(
            .silenced, [.r00: .pass, .r10: .dncUnit], name: "old()",
            facts: RowFacts(silenceMarkers: ["with-known-issue"], changedHelperFiles: ["C.swift"])
        )
        let judged = try #require(try Fixture.evaluate([row], context: Fixture.context(linkage: linkage)).rows.first)
        #expect(judged.verdict?.primary == .x03)
        #expect(FindingTableRenderer.whereText(.row(judged)) { $0 } == "C.swift [helper], \(place)")
    }
}
