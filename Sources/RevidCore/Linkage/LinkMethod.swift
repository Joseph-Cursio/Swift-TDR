/// How a row was linked to a hunk (WL-1).
public enum LinkMethod: String, CaseIterable, Hashable, Sendable, Codable {
    /// The symbols the test body and context reference meet the hunk's changed symbols.
    case `static`
    /// A production stack frame of an ERROR or CRASH cell falls in the hunk.
    case stack
}
