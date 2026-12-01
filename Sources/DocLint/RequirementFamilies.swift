/// The PRD's requirement-ID families: the area prefixes its reading guide lists, the other ID
/// families it defines in tables (goals, non-goals, use cases, assumptions, metrics, risks, open
/// questions), and the prefixes it retired.
public enum RequirementFamilies {
    /// Area prefixes from the reading guide (`IN` inputs ... `SW` Swift).
    public static let areas: [String] = [
        "IN", "ID", "CL", "EX", "NO", "FI", "NZ", "WL", "CM", "TQ", "TK", "RP", "CF", "NFR", "SW",
    ]

    /// The PRD's other ID families: goals (§3.1), non-goals (§3.2), use cases (§4),
    /// validation assumptions (§5), success metrics (§13.2), risks (§14), open questions (§17).
    public static let others: [String] = ["G", "NG", "UC", "VA", "SM", "RK", "OQ"]

    /// Prefixes no current requirement carries. `FR` was v0.1's functional-requirement prefix;
    /// a reference to one is unknown unless the allowlist names it.
    public static let retired: [String] = ["FR"]

    /// Every prefix a reference is checked for, longest first, so `NFR` and `NG` win over
    /// shorter prefixes in a regular-expression alternation.
    public static var all: [String] {
        (areas + others + retired).sorted { lhs, rhs in
            lhs.count == rhs.count ? lhs < rhs : lhs.count > rhs.count
        }
    }

    /// `all` as a regular-expression alternation.
    static var alternation: String { all.joined(separator: "|") }
}
