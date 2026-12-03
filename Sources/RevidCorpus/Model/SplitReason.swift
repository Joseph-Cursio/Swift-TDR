/// Why an eligible repository is in its split.
public enum SplitReason: String, Codable, CaseIterable, Hashable, Sendable {
    /// The seeded split hash put it there.
    case hash
    /// It is on the committed contamination list, so it is forced to tuning.
    case contamination
}
