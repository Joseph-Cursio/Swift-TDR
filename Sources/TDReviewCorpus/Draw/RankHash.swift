import TDReviewCore

/// The seeded hashes the split and draws rank by: SHA-256 hex of `"<seed>|<purpose>|<identity>"`
/// (``ContentHash``). A repository's or pull request's hash depends only on the seed and its own
/// identity, so the order never depends on list order, and adding candidates never reorders the
/// existing ones. No random number generator or `shuffled(using:)` is involved, whose algorithm the
/// standard library may change (NFR-1).
public enum RankHash {
    /// `SHA256("<seed>|split|<databaseId>")`.
    public static func split(seed: String, databaseId: Int) -> String {
        ContentHash.sha256("\(seed)|split|\(databaseId)")
    }

    /// `SHA256("<seed>|repo|<databaseId>")`.
    public static func repository(seed: String, databaseId: Int) -> String {
        ContentHash.sha256("\(seed)|repo|\(databaseId)")
    }

    /// `SHA256("<seed>|pr|<databaseId>|<number>")`.
    public static func pullRequest(seed: String, databaseId: Int, number: Int) -> String {
        ContentHash.sha256("\(seed)|pr|\(databaseId)|\(number)")
    }
}
