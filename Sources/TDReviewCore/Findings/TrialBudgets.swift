/// TQ-1's and N3's wording for property-check trial budgets (SW-16b, D16).
public enum TrialBudgets {
    /// Each distinct budget once, ascending, joined with " or "; a missing budget reads
    /// "the library's default number of".
    public static func text(_ budgets: [Int?]) -> String {
        let known = Array(Set(budgets.compactMap(\.self))).sorted().map(String.init)
        let unknown = budgets.contains { $0 == nil } || budgets.isEmpty
        return (known + (unknown ? ["the library's default number of"] : [])).joined(separator: " or ")
    }
}
