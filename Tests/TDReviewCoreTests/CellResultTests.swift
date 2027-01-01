import Foundation
import TDReviewCore
import Testing

/// NO-1, NO-2, NO-5: the cell model's JSON, evidence order and bounded logs.
@Suite("Cell results: outcome JSON, evidence order, bounded logs (NO-1, NO-2, NO-5)")
struct CellResultTests {
    @Test("Every outcome survives a JSON round trip under its §6.5 kind", arguments: [
        Outcome.pass, .xpass, .fail(site: .assertion), .fail(site: .setup), .fail(site: .outside), .error, .crash,
        .timeout, .skipped, .xfail, .dncUnit, .dncCollateral, .dncTarget, .harnessIncompatible(reason: "new target"),
        .notRun, .unattributed, .cancelled, .infra(raw: "testExploded"), .infra(raw: nil), .flaky(failures: 2, runs: 3),
        .unconfirmed, .absent, .notMeaningful,
    ])
    func outcomeRoundTrip(outcome: Outcome) throws {
        let data = try JSONEncoder().encode(outcome)
        #expect(try JSONDecoder().decode(Outcome.self, from: data) == outcome)
    }

    @Test("NO-1: a native string appears only in an INFRA outcome's raw field")
    func rawOnlyOnInfra() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = String(bytes: try encoder.encode(Outcome.infra(raw: "testExploded")), encoding: .utf8)
        #expect(json == #"{"kind":"INFRA","raw":"testExploded"}"#)
        let fail = String(bytes: try encoder.encode(Outcome.fail(site: .assertion)), encoding: .utf8)
        #expect(fail == #"{"kind":"FAIL","site":"assertion"}"#)
    }

    @Test("An unknown kind does not decode")
    func unknownKind() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(Outcome.self, from: Data(#"{"kind":"MAYBE"}"#.utf8))
        }
    }

    @Test("NFR-1: issues sort by location, then message; located issues come first")
    func issueOrder() {
        let late = IssueEvidence(location: IssueLocation(path: "A.swift", line: 9), message: "b")
        let early = IssueEvidence(location: IssueLocation(path: "A.swift", line: 2, column: 4), message: "z")
        let otherFile = IssueEvidence(location: IssueLocation(path: "B.swift", line: 1), message: "a")
        let unlocated = IssueEvidence(location: nil, message: "a")
        let cell = CellResult(outcome: .fail(site: .assertion), issues: [unlocated, otherFile, late, early])
        #expect(cell.issues == [early, late, otherFile, unlocated])
        #expect(cell.provenance == .author)
        #expect(cell.issues.allSatisfy { $0.provenance == .author })
    }

    @Test("NO-2: a long log keeps its tail within the limit; a short one is unchanged")
    func boundedLog() {
        #expect(CellResult.boundedLog("short") == "short")
        let long = String(repeating: "x", count: 10_000) + "END"
        let bounded = CellResult.boundedLog(long)
        #expect(bounded.utf8.count <= CellResult.logLimit)
        #expect(bounded.hasPrefix("[log truncated]\n"))
        #expect(bounded.hasSuffix("END"))
        let multibyte = String(repeating: "é", count: 5_000)
        #expect(CellResult.boundedLog(multibyte).utf8.count <= CellResult.logLimit)
    }

    @Test("NO-5: provenance is always written")
    func provenanceWritten() throws {
        let json = String(bytes: try JSONEncoder().encode(CellResult(outcome: .pass)), encoding: .utf8)
        #expect(json?.contains(#""provenance":"author""#) == true)
        #expect(Provenance.toolGenerated.rawValue == "tool-generated")
    }
}
