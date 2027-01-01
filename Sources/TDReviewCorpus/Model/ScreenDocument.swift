/// `draws/<name>/screen.json`: the tool that screened a draw and one ``ScreenEntry`` per drawn
/// pull request, in draw order. Read from committed objects in the clones only (offline), so two
/// screens of the same clones with the same tool write the same bytes (NFR-1).
public struct ScreenDocument: Codable, Hashable, Sendable {
    /// The draw's name.
    public var name: String
    /// The TD-Review commit that screened it.
    public var revidCommit: String
    /// Whether that commit's tracked tree was dirty.
    public var revidDirty: Bool
    /// The first line of `swift --version`.
    public var toolchainLine: String?
    /// The rule table's fingerprint.
    public var ruleTable: String
    /// The entries, in the draw's order.
    public var prs: [ScreenEntry]

    /// A document of `prs` for the draw `name`, screened by `identity`.
    public init(name: String, identity: ToolIdentity, prs: [ScreenEntry]) {
        self.name = name
        revidCommit = identity.revidCommit
        revidDirty = identity.revidDirty
        toolchainLine = identity.toolchainLine
        ruleTable = identity.ruleTable
        self.prs = prs
    }
}
