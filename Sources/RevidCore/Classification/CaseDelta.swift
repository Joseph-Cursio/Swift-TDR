/// The static case delta of a parameterised test (ID-4, D8).
public enum CaseDelta: Hashable, Sendable, Codable {
    /// Computed from array literals. `added`/`removed` are counts.
    case counted(added: Int, removed: Int)
    /// Not every collection is an array literal on both sides.
    case notStatic

    /// `1 case added (static)`, `2 cases added, 1 removed (static)`, `case delta: not static`.
    /// `nil` when nothing was added or removed.
    public var annotation: String? {
        switch self {
        case .notStatic:
            return "case delta: not static"

        case let .counted(added, removed):
            func phrase(_ count: Int, _ verb: String) -> String {
                "\(count) \(count == 1 ? "case" : "cases") \(verb)"
            }
            switch (added, removed) {
            case (0, 0):
                return nil

            case (_, 0):
                return "\(phrase(added, "added")) (static)"

            case (0, _):
                return "\(phrase(removed, "removed")) (static)"

            default:
                return "\(phrase(added, "added")), \(removed) removed (static)"
            }
        }
    }
}
