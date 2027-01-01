import Foundation

/// `corpus screen` and `corpus sheet`; the build step regenerates the sheet here too.
public extension CorpusOperations {
    /// Screens every pull request of the draw `name` from the clones under `clones`, offline, and
    /// writes `screen.json` and the regenerated `sheet.tsv`. Static screens may run on any draw,
    /// opened or not: they are the diff screen §13.3's strata are defined by.
    @discardableResult
    static func screenDraw(
        _ name: String,
        clones: URL,
        store: CorpusStore,
        identity: ToolIdentity,
        git: CorpusGit = CorpusGit()
    ) throws -> ScreenDocument {
        try store.requireLedgerEntry(name)
        let draw = try store.readDraw(name)
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: clones.path, isDirectory: &isDirectory)
        guard exists, isDirectory.boolValue else {
            throw CorpusError.missingInput("the clones directory \(clones.path) does not exist (run corpus fetch)")
        }
        let screener = PRScreener(clones: clones, git: git)
        let screen = ScreenDocument(name: name, identity: identity, prs: draw.prs.map(screener.screen))
        try store.writeScreen(screen)
        try regenerateSheet(name, store: store)
        return screen
    }

    /// Rewrites `sheet.tsv` of the draw `name` from its `draw.json` and, when present, its
    /// `screen.json` and `build.json`, keeping the key columns the existing sheet holds
    /// (``checkedSheetKeys(_:store:rows:)``), so no labeller's key is lost.
    @discardableResult
    static func regenerateSheet(_ name: String, store: CorpusStore) throws -> [SheetRow] {
        try store.requireLedgerEntry(name)
        let draw = try store.readDraw(name)
        var rows = sheetRows(draw: draw, screen: try store.readScreen(name), build: try store.readBuild(name))
        let keys = try checkedSheetKeys(name, store: store, rows: rows)
        for index in rows.indices {
            rows[index].keys = keys[rows[index].pullRequest] ?? rows[index].keys
        }
        try store.writeSheet(name, rows: rows)
        return rows
    }

    /// The key columns of the draw `name`'s existing `sheet.tsv` by pull request (empty when there is
    /// none), read without writing anything. A sheet that is not UTF-8 or UTF-16 text, lacks the header
    /// or a key column, holds a malformed quoted cell, or holds keys for a pull request `rows` does not
    /// have is refused, so a build can check it before its first TD-Review run.
    @discardableResult
    static func checkedSheetKeys(_ name: String, store: CorpusStore, rows: [SheetRow]) throws -> [String: [String]] {
        let sheet = store.drawFile(name, "sheet.tsv")
        guard store.exists(sheet) else {
            return [:]
        }
        let path = store.relativePath(sheet)
        let keys = try RunSheet.keys(fromTSV: try RunSheet.text(of: try store.read(sheet), path: path), path: path)
        let orphans = Set(keys.keys).subtracting(rows.map(\.pullRequest)).sorted()
        guard orphans.isEmpty else {
            throw CorpusError.refusal(
                "\(path) holds keys for pull requests the draw does not have (\(orphans.joined(separator: ", "))); "
                    + "regenerating it would drop them"
            )
        }
        return keys
    }

    /// The run sheet's rows: one per drawn pull request in draw order, with its screen entry's
    /// columns when screened and its build entry's when built; a build entry recorded for another
    /// landed pair than the screen's reads `stale-pair`, with no causes.
    static func sheetRows(draw: DrawDocument, screen: ScreenDocument?, build: BuildDocument? = nil) -> [SheetRow] {
        let screened = Dictionary((screen?.prs ?? []).map { ($0.id, $0) }) { first, _ in first }
        let built = Dictionary((build?.prs ?? []).map { ($0.id, $0) }) { first, _ in first }
        return draw.prs.map { drawn in
            var row = SheetRow(drawn: drawn, split: draw.split)
            if let entry = screened[drawn.id] {
                row.apply(entry)
            }
            if let entry = built[drawn.id] {
                row.apply(entry, stale: entry.builtPairDiffers(from: screened[drawn.id]))
            }
            return row
        }
    }
}
