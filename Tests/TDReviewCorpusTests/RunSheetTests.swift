import Foundation
@testable import TDReviewCorpus
import Testing

@Suite("Run sheets: one row per drawn PR, empty key columns, third-party text sanitised")
struct RunSheetTests {
    private var drawn: DrawnPullRequest {
        DrawnPullRequest(
            id: "owner/repo#12",
            databaseId: 3,
            number: 12,
            url: "https://github.com/owner/repo/pull/12",
            mergedDay: CorpusFixtures.asOf,
            mergeCommit: "m",
            mergeParents: ["p"],
            headRefOid: "h",
            baseRefOid: "b",
            commitCount: 1,
            inclusion: InclusionIntegers(reposDrawn: 1, reposInSplit: 1, prsDrawnInRepo: 1, prsAvailableInRepo: 1)
        )
    }

    @Test("Tabs, carriage returns and line feeds in a field become spaces")
    func sanitising() {
        #expect(RunSheet.sanitised("a\tb\rc\nd\r\ne") == "a b c d  e")
        var row = SheetRow(drawn: drawn, split: .evaluation)
        row.causeHead = "error:\tline one\nline two"
        row.strata = ["dropped", "modified\t"]
        let lines = RunSheet.tsv([row]).split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.count == 3)
        #expect(lines[2].isEmpty)
        let fields = lines[1].split(separator: "\t", omittingEmptySubsequences: false)
        #expect(fields.count == RunSheet.columns.count)
        #expect(fields[7] == "dropped,modified ")
        #expect(fields[13] == "error: line one line two")
    }

    @Test("The header names every column and the key columns are empty")
    func layout() {
        let text = RunSheet.tsv([SheetRow(drawn: drawn, split: .evaluation)])
        let lines = text.split(separator: "\n")
        #expect(lines[0] == Substring(RunSheet.columns.joined(separator: "\t")))
        let fields = lines[1].split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        let leading = ["owner/repo#12", "https://github.com/owner/repo/pull/12", "2026-12-01", "evaluation"]
        #expect(Array(fields.prefix(4)) == leading)
        let keyColumnsEmpty = fields.suffix(4).allSatisfy(\.isEmpty)
        #expect(keyColumnsEmpty)
        #expect(RunSheet.columns.suffix(4) == [
            "va7_pr_type_labeller_1", "va7_pr_type_labeller_2", "va7_pr_type_adjudicated", "notes",
        ])
    }

    /// The fixture's sheet with labeller keys on its first row, as text.
    private static func keyedSheet(_ fixture: BuildDrawFixture, notes: String) throws -> String {
        var rows = try fixture.sheetLines()
        rows[1][rows[1].count - 4] = "feature"
        rows[1][rows[1].count - 1] = notes
        return rows.map { $0.joined(separator: "\t") }.joined(separator: "\n") + "\n"
    }

    @Test("Key fields keep separators other than the line feed: U+2028, U+000C, U+0085 survive a round trip")
    func otherSeparators() throws {
        let notes = "flaky on CI\u{2028}see run 3\u{000C}page\u{0085}next\u{000B}tab"
        var row = SheetRow(drawn: drawn, split: .evaluation)
        row.keys = ["bugfix", "", "", notes]
        let text = RunSheet.tsv([row])
        #expect(try RunSheet.keys(fromTSV: text) == ["owner/repo#12": ["bugfix", "", "", notes]])
        var again = SheetRow(drawn: drawn, split: .evaluation)
        again.keys = try RunSheet.keys(fromTSV: text)["owner/repo#12"] ?? []
        #expect(RunSheet.tsv([again]) == text)
    }

    @Test("A UTF-16 sheet (a spreadsheet's Unicode Text) keeps its keys and is rewritten as UTF-8")
    func utf16Sheet() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let text = try Self.keyedSheet(fixture, notes: "café")
        var bytes = Data([0xFF, 0xFE])
        bytes.append(text.data(using: .utf16LittleEndian) ?? Data())
        try fixture.store.write(bytes, to: fixture.store.drawFile("d1", "sheet.tsv"))
        let rows = try CorpusOperations.regenerateSheet("d1", store: fixture.store)
        #expect(rows[0].keys == ["feature", "", "", "café"])
        #expect(try fixture.sheetLines()[1].suffix(4) == ["feature", "", "", "café"])
    }

    @Test("A sheet that is not UTF-8, lacks a key column, or keys an unknown PR is refused and left as it is")
    func unreadableSheets() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let sheet = fixture.store.drawFile("d1", "sheet.tsv")
        let text = try Self.keyedSheet(fixture, notes: "café")
        let macRoman = try #require(text.data(using: .macOSRoman))
        let header = RunSheet.columns.joined(separator: "\t")
        let shortHeader = text.replacingOccurrences(of: header, with: header.replacingOccurrences(
            of: "\tva7_pr_type_labeller_1", with: ""
        ))
        let orphan = text + "owner/gone#9" + String(repeating: "\t", count: RunSheet.columns.count - 1) + "kept\n"
        for bytes in [macRoman, Data(shortHeader.utf8), Data(orphan.utf8)] {
            try fixture.store.write(bytes, to: sheet)
            #expect(throws: CorpusError.self) { try CorpusOperations.regenerateSheet("d1", store: fixture.store) }
            #expect(try fixture.store.read(sheet) == bytes)
        }
    }

    @Test("A spreadsheet's quoted multi-line note keeps all its text; its line break becomes a space")
    func quotedMultiLineNote() throws {
        var row = SheetRow(drawn: drawn, split: .evaluation)
        row.keys = ["bugfix", "", "", "placeholder"]
        let written = RunSheet.tsv([row]).replacingOccurrences(of: "\n", with: "\r\n")
        let text = written.replacingOccurrences(of: "placeholder", with: "\"first line\nsecond line, important\"")
        let expected = ["owner/repo#12": ["bugfix", "", "", "first line second line, important"]]
        #expect(try RunSheet.keys(fromTSV: text) == expected)
        let tabbed = written.replacingOccurrences(of: "bugfix", with: "\"bug\tfix\r\nlater\"")
        #expect(try RunSheet.keys(fromTSV: tabbed)["owner/repo#12"]?.first == "bug fix later")
    }

    @Test("A quoted cell's doubled quotes read as one, and a key holding a quote round-trips quoted")
    func doubledQuotes() throws {
        var row = SheetRow(drawn: drawn, split: .evaluation)
        row.keys = ["", "", "", "placeholder"]
        let text = RunSheet.tsv([row]).replacingOccurrences(of: "placeholder", with: "\"said \"\"x\"\"\"")
        #expect(try RunSheet.keys(fromTSV: text)["owner/repo#12"] == ["", "", "", "said \"x\""])
        row.keys = ["", "", "", "said \"x\""]
        let written = RunSheet.tsv([row])
        #expect(written.contains("\t\"said \"\"x\"\"\"\n"))
        #expect(try RunSheet.keys(fromTSV: written)["owner/repo#12"] == ["", "", "", "said \"x\""])
        let plain = RunSheet.tsv([SheetRow(drawn: drawn, split: .evaluation)])
        #expect(!plain.contains("\""))
    }

    @Test("An unterminated quote, or a row whose first field is no pull request, is refused, not truncated")
    func malformedQuotes() throws {
        var row = SheetRow(drawn: drawn, split: .evaluation)
        row.keys = ["", "", "", "placeholder"]
        let text = RunSheet.tsv([row])
        let open = text.replacingOccurrences(of: "placeholder", with: "\"never closed")
        #expect(throws: CorpusError.self) { try RunSheet.keys(fromTSV: open) }
        let stray = text + "see run 3\n"
        #expect(throws: CorpusError.self) { try RunSheet.keys(fromTSV: stray) }
        #expect(try RunSheet.keys(fromTSV: text + "\t\t\n \n").count == 1)
    }

    @Test("Regenerating a sheet whose notes cell a spreadsheet quoted across lines keeps the whole note")
    func regenerateQuotedNote() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let sheet = fixture.store.drawFile("d1", "sheet.tsv")
        let text = try Self.keyedSheet(fixture, notes: "\"flaky on CI\nsee run 3\"")
        try fixture.store.write(Data(text.utf8), to: sheet)
        let rows = try CorpusOperations.regenerateSheet("d1", store: fixture.store)
        #expect(rows[0].keys == ["feature", "", "", "flaky on CI see run 3"])
        #expect(try fixture.sheetLines()[1].suffix(4) == ["feature", "", "", "flaky on CI see run 3"])
    }
}
