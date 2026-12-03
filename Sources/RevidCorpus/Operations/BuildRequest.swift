/// `corpus build`'s parameters.
public struct BuildRequest: Hashable, Sendable {
    /// The draw to build.
    public var name: String
    /// `--open`: an evaluation draw is built only with it, and building records it opened.
    public var open: Bool
    /// `--only`: the pull requests to build (`owner/name#N`); nil builds every one not built yet.
    public var only: [String]?

    /// A request of the given values.
    public init(name: String, open: Bool = false, only: [String]? = nil) {
        self.name = name
        self.open = open
        self.only = only
    }
}
