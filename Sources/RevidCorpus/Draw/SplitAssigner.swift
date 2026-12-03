/// §13.3's split by repository, seeded and committed with the frame. A repository is tuning when
/// the first 8 bytes of ``RankHash/split(seed:databaseId:)``, read as a big-endian `UInt64`, fall
/// below `tuning_permille / 1000 × 2^64`; the share is an integer in thousandths, so no floating
/// point decides a split. Repositories on the contamination list (matched case-insensitively by any
/// of their `owner/name` spellings) are tuning whatever their hash.
public struct SplitAssigner: Hashable, Sendable {
    /// The seed.
    public let seed: String
    /// The tuning share, in thousandths (0 to 1000).
    public let tuningPermille: Int
    private let contamination: Set<String>

    /// An assigner; a share outside 0...1000 throws ``CorpusError/invalidInput(_:)``.
    public init(seed: String, tuningPermille: Int, contamination: [String]) throws {
        guard (0...1_000).contains(tuningPermille) else {
            throw CorpusError.invalidInput("the tuning share must be 0 to 1000 thousandths, not \(tuningPermille)")
        }
        self.seed = seed
        self.tuningPermille = tuningPermille
        self.contamination = Set(contamination.map { $0.lowercased() })
    }

    /// The `UInt64` threshold below which a hash prefix is tuning: ⌊permille × 2^64 / 1000⌋.
    /// Nil for 1000, where every repository is tuning.
    public static func threshold(permille: Int) -> UInt64? {
        guard permille < 1_000 else {
            return nil
        }
        let divided = UInt64(1_000).dividingFullWidth((high: UInt64(max(0, permille)), low: 0))
        return divided.quotient
    }

    /// Whether the split hash alone puts `databaseId` in tuning.
    public static func hashSaysTuning(seed: String, databaseId: Int, tuningPermille: Int) -> Bool {
        guard let threshold = threshold(permille: tuningPermille) else {
            return true
        }
        let prefix = RankHash.split(seed: seed, databaseId: databaseId).prefix(16)
        guard let value = UInt64(prefix, radix: 16) else {
            return false
        }
        return value < threshold
    }

    /// The split of the repository `databaseId`, known by `names` (`owner/name` spellings).
    public func assign(databaseId: Int, names: [String]) -> SplitAssignment {
        if names.contains(where: { contamination.contains($0.lowercased()) }) {
            return SplitAssignment(split: .tuning, reason: .contamination)
        }
        let tuning = Self.hashSaysTuning(seed: seed, databaseId: databaseId, tuningPermille: tuningPermille)
        return SplitAssignment(split: tuning ? .tuning : .evaluation, reason: .hash)
    }
}
