/// One quoted acceptance string that names an Appendix A golden (§16 M0).
public struct GoldenQuote: Hashable, Sendable {
    /// The requirement whose acceptance cell holds it (`TQ-3`).
    public let requirement: String
    /// The PRD line of that row, 1-based.
    public let line: Int
    /// The text between the quotes, whitespace collapsed.
    public let text: String
    /// The goldens its sentence names, in order.
    public let goldens: [Golden]

    /// A golden an acceptance sentence can name.
    public enum Golden: Hashable, Sendable {
        /// `§A` (all of Appendix A) or one of its subsections (`§A.4`).
        case section(String)
        /// "Appendix A golden (M1 variant)": the committed terminal report.
        case m1Variant

        /// How a violation names it.
        var name: String {
            switch self {
            case let .section(id): "the fenced blocks of Appendix \(id.dropFirst())"
            case .m1Variant: RepositoryLayout.m1Golden
            }
        }
    }
}
