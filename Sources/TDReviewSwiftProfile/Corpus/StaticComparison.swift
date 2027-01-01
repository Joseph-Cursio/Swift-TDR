/// One of SW-9's static manifest comparisons in a ``StaticScreenResult`` (E91).
public enum StaticComparison: String, Codable, CaseIterable, Hashable, Sendable {
    /// Compared, and the compared part differs.
    case differs
    /// Compared, and the compared part is the same.
    case same
    /// Not compared: a package-level reason stopped the comparison, or the manifests cannot be
    /// compared statically (D19).
    case notCompared = "not-compared"
}
