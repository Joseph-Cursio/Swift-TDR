/// One configuration key as a run resolved it (CF-3): its value and where it came from.
public struct ConfigEntry: Hashable, Sendable, Codable {
    /// The ``source`` of a value that nobody set.
    public static let profileDefault = "profile default"

    public var key: String
    /// The value, one item per list element; a scalar is one item; empty when unset.
    public var values: [String]
    /// `command line (--tier)`, `.td-review.yml at base 3f1c2ab`, or `profile default`.
    public var source: String

    public init(key: String, values: [String], source: String) {
        self.key = key
        self.values = values
        self.source = source
    }
}
