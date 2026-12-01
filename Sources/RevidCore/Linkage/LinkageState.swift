/// Whether WL-1's static linkage ran (E45).
public enum LinkageState: Hashable, Sendable, Codable {
    case built
    /// Not built, with the reason the report prints.
    case notBuilt(reason: String)

    public var isBuilt: Bool { self == .built }
}
