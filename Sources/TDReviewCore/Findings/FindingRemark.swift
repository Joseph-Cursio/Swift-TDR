/// What a finding says of other declarations of the repository, such as the test that may have replaced a deleted one.
/// The names are the repository's, so the Markdown comment shows them as code (NFR-14), and they stand apart here.
public struct FindingRemark: Hashable, Sendable, Codable, Comparable {
    /// TD-Review's own words, before the names.
    public var label: String
    /// At least one.
    public var names: [String]
    /// How many more there are than ``names``.
    public var more: Int

    /// `names`, of which the first `limit` are shown, or `nil` when there are none.
    init?(_ label: String, _ names: [String], limit: Int = 1) {
        guard !names.isEmpty else {
            return nil
        }
        self.label = label
        self.names = Array(names.prefix(limit))
        more = names.count - self.names.count
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.text < rhs.text
    }

    /// As the terminal and the JSON have it.
    public var text: String {
        text(name: ClassificationTextQuoting.quoted)
    }

    func text(name: (String) -> String) -> String {
        "\(label) \(names.map(name).joined(separator: ", "))" + (more > 0 ? " and \(more) more" : "")
    }
}
