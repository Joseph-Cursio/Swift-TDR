/// A rule's texts, verbatim from §7.7 (FI-6, E34). "—" is kept where the PRD has it.
public struct RuleText: Hashable, Sendable, Codable {
    public var title: String
    public var whyFlagged: String
    public var whyBenign: String
    /// X1 (E140): the title when a new test of the same changed code passes with the change and without it.
    public var titleBesideUnprovenTest: String?

    public init(_ title: String, flagged whyFlagged: String, benign whyBenign: String) {
        self.title = title
        self.whyFlagged = whyFlagged
        self.whyBenign = whyBenign
        titleBesideUnprovenTest = nil
    }

    func besideUnprovenTest(_ title: String) -> Self {
        var copy = self
        copy.titleBesideUnprovenTest = title
        return copy
    }

    /// Every title and sentence the rule has.
    var all: [String] {
        [title, whyFlagged, whyBenign] + [titleBesideUnprovenTest].compactMap(\.self)
    }
}
