/// What a draw asks for: a name, a split, m repositories, up to k pull requests from each, and the
/// draw seed.
public struct DrawParameters: Hashable, Sendable {
    /// The draw's name (its directory under `draws/`).
    public var name: String
    /// The split it draws from.
    public var split: CorpusSplit
    /// Repositories to draw (m).
    public var repos: Int
    /// Pull requests per repository (k).
    public var perRepo: Int
    /// The draw seed.
    public var seed: String

    /// Parameters of the given values.
    public init(name: String, split: CorpusSplit, repos: Int, perRepo: Int, seed: String) {
        self.name = name
        self.split = split
        self.repos = repos
        self.perRepo = perRepo
        self.seed = seed
    }

    /// The default draw seed: `<frame seed>|<draw name>`.
    public static func defaultSeed(frameSeed: String, name: String) -> String {
        frameSeed + "|" + name
    }

    /// Throws ``CorpusError/invalidInput(_:)`` unless the name is a plain directory name
    /// (``validateName(_:)``) and m and k are positive.
    public func validate() throws {
        try Self.validateName(name)
        guard repos > 0, perRepo > 0 else {
            throw CorpusError.invalidInput("--repos and --per-repo must be positive")
        }
    }

    /// Throws ``CorpusError/invalidInput(_:)`` unless `name` is a plain directory name: letters, digits,
    /// `.`, `_`, `-`, not starting with `.` or `-`, so it never resolves outside `draws/`.
    public static func validateName(_ name: String) throws {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard let first = name.first, first != ".", first != "-", name.allSatisfy(allowed.contains) else {
            throw CorpusError.invalidInput(
                "a draw name is letters, digits, '.', '_' and '-', not starting with '.' or '-'"
            )
        }
    }
}
