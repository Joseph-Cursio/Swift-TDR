/// A rule's texts, verbatim from §7.7 (FI-6, E34). "—" is kept where the PRD has it.
public struct RuleText: Hashable, Sendable, Codable {
    public var title: String
    public var whyFlagged: String
    public var whyBenign: String

    public init(_ title: String, flagged whyFlagged: String, benign whyBenign: String) {
        self.title = title
        self.whyFlagged = whyFlagged
        self.whyBenign = whyBenign
    }
}
