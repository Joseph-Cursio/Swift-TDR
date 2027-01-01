/// One draw in `ledger.json`: its parameters, the tool that drew it and whether it has been opened
/// (§13.3: an evaluation draw's list and key are committed before its first run).
public struct LedgerEntry: Codable, Hashable, Sendable {
    /// The draw's name.
    public var name: String
    /// The split it draws from.
    public var split: CorpusSplit
    /// The draw seed.
    public var seed: String
    /// Repositories requested (m).
    public var repos: Int
    /// Pull requests requested per repository (k).
    public var perRepo: Int
    /// The frame's day.
    public var asOf: CorpusDay
    /// The digest of the frame it was drawn from (``CorpusFrame/digest()``); every draw of one ledger
    /// records the same one, since the frame is frozen once a draw exists.
    public var frameSha256: String
    /// The TD-Review commit that drew it.
    public var revidCommit: String
    /// Whether that commit's tracked tree was dirty.
    public var revidDirty: Bool
    /// The rule table's fingerprint at draw time.
    public var ruleTable: String
    /// Whether a build has opened the draw.
    public var opened: Bool
    /// `git rev-parse HEAD` of the checkout the corpus tool ran from when a build opened it; not read
    /// from the binary (``openedRevidBinary`` names that).
    public var openedRevidCommit: String?
    /// The SHA-256 of the TD-Review binary that opened it.
    public var openedRevidBinary: String?
}
