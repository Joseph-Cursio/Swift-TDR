/// `draws/<name>/build.json`: the tool that built a draw and one ``BuildEntry`` per drawn pull request,
/// in draw order. Written after every pull request, so an interrupted build resumes where it stopped.
/// Every batch of one draw runs under the same toolchain line, the same TD-Review binary (by its
/// SHA-256; `td-review --version` is the same on every commit) and the same `revid.yml` (by its SHA-256).
public struct BuildDocument: Codable, Hashable, Sendable {
    /// The draw's name.
    public var name: String
    /// `git rev-parse HEAD` of the checkout the corpus tool ran from at the first batch. It is not read
    /// from the binary (`td-review --version` names no commit), so it need not be the commit the binary was
    /// built from: ``revidBinarySha256`` names the binary, and the build refuses a binary whose rule
    /// table differs from this checkout's.
    public var revidCommit: String
    /// Whether that checkout had tracked changes other than to the corpus outputs.
    public var revidDirty: Bool
    /// The rule table's fingerprint: the checkout's, which the binary's `td-review rules` was checked to
    /// match before the first pull request ran.
    public var ruleTable: String
    /// The first line of `swift --version`.
    public var toolchainLine: String
    /// The first line of `td-review --version` of the binary that built the draw.
    public var revidVersion: String
    /// The SHA-256 of the TD-Review binary that built the draw.
    public var revidBinarySha256: String
    /// The SHA-256 of the `revid.yml` every `td-review pr` of the draw was passed.
    public var revidConfigSha256: String
    /// The entries, in the draw's order.
    public var prs: [BuildEntry]

    /// A document of `prs` for the draw `name`, built by `identity` with a TD-Review binary of `revidVersion`
    /// and SHA-256 `revidBinarySha256`, under a `revid.yml` of SHA-256 `revidConfigSha256`.
    public init(
        name: String,
        identity: ToolIdentity,
        toolchainLine: String,
        revidVersion: String,
        revidBinarySha256: String,
        revidConfigSha256: String,
        prs: [BuildEntry]
    ) {
        self.name = name
        revidCommit = identity.revidCommit
        revidDirty = identity.revidDirty
        ruleTable = identity.ruleTable
        self.toolchainLine = toolchainLine
        self.revidVersion = revidVersion
        self.revidBinarySha256 = revidBinarySha256
        self.revidConfigSha256 = revidConfigSha256
        self.prs = prs
    }
}
