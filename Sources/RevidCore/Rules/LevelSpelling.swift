/// FI-4: the only text path to a ``VerdictLevel``. Anything outside §6.7's closed list throws,
/// `pending` included: it exists only inside commit-review timelines.
public enum LevelSpelling {
    /// FI-4: the level spelled `text`; throws for anything outside §6.7's list.
    public static func parse(_ text: String) throws(RuleTableError) -> VerdictLevel {
        guard let level = VerdictLevel(rawValue: text) else {
            throw RuleTableError("unknown level '\(text)' (FI-4: \(VerdictLevel.allCases.map(\.rawValue)))")
        }
        return level
    }
}
