import Foundation

/// The corpus files by record type.
public extension CorpusStore {
    /// `frame.json`.
    func readFrame() throws -> FrameHeader {
        try readJSON(FrameHeader.self, from: frameURL)
    }

    /// `frame-repos.jsonl`.
    func readFrameRepos() throws -> [FrameRepo] {
        try readJSONLines(FrameRepo.self, from: frameReposURL)
    }

    /// `frame.json` and `frame-repos.jsonl`.
    func readCorpusFrame() throws -> CorpusFrame {
        CorpusFrame(header: try readFrame(), repos: try readFrameRepos())
    }

    /// Writes `frame.json` and `frame-repos.jsonl` (sorted by URL).
    func writeFrame(_ frame: CorpusFrame) throws {
        try writeJSON(frame.header, to: frameURL)
        try writeJSONLines(frame.repos.sorted { $0.url < $1.url }, to: frameReposURL)
    }

    /// `ledger.json`, or an empty ledger when there is none yet.
    func readLedger() throws -> Ledger {
        guard exists(ledgerURL) else {
            return Ledger()
        }
        return try readJSON(Ledger.self, from: ledgerURL)
    }

    /// Writes `ledger.json`.
    func writeLedger(_ ledger: Ledger) throws {
        try writeJSON(ledger, to: ledgerURL)
    }

    /// The ledger entry of the draw `name`; a draw the ledger does not record (an interrupted draw's
    /// leftover directory, or a name outside `draws/`) throws ``CorpusError/missingInput(_:)``.
    @discardableResult
    func requireLedgerEntry(_ name: String) throws -> LedgerEntry {
        try DrawParameters.validateName(name)
        guard let entry = try readLedger().entry(named: name) else {
            throw CorpusError.missingInput("the ledger has no draw named \(name)")
        }
        return entry
    }

    /// `contamination.json`.
    func readContamination() throws -> ContaminationList {
        try readJSON(ContaminationList.self, from: contaminationURL)
    }

    /// `prs/<database_id>.json`, or nil when it has not been fetched.
    func readPullRequests(databaseId: Int) throws -> PullRequestFile? {
        let url = pullRequestsURL(databaseId: databaseId)
        guard exists(url) else {
            return nil
        }
        return try readJSON(PullRequestFile.self, from: url)
    }

    /// Writes `prs/<database_id>.json` (pull requests sorted by number).
    func writePullRequests(_ file: PullRequestFile) throws {
        var sorted = file
        sorted.prs.sort { $0.number < $1.number }
        try writeJSON(sorted, to: pullRequestsURL(databaseId: file.databaseId))
    }

    /// `draws/<name>/draw.json`; a name that is not a plain directory name throws
    /// ``CorpusError/invalidInput(_:)`` before any path is read.
    func readDraw(_ name: String) throws -> DrawDocument {
        try DrawParameters.validateName(name)
        return try readJSON(DrawDocument.self, from: drawFile(name, "draw.json"))
    }

    /// Writes `draws/<name>/draw.json`.
    func writeDraw(_ draw: DrawDocument) throws {
        try writeJSON(draw, to: drawFile(draw.name, "draw.json"))
    }

    /// Writes `draws/<name>/sheet.tsv`.
    func writeSheet(_ name: String, rows: [SheetRow]) throws {
        try write(Data(RunSheet.tsv(rows).utf8), to: drawFile(name, "sheet.tsv"))
    }
}
