/// Where one ID is defined: its file and every line that defines it.
public struct DefinitionSite: Hashable, Sendable {
    /// Path relative to the linted root.
    public let path: String
    /// 1-based lines, ascending. More than one is a violation.
    public var lines: [Int]

    /// Creates a site.
    public init(path: String, lines: [Int]) {
        self.path = path
        self.lines = lines
    }
}
