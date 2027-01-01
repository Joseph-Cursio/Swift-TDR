/// CF-3 in the report's header (RP-1, E58): the file the configuration came from and every key
/// with its value and source.
public struct ConfigReport: Hashable, Sendable, Codable {
    /// `.td-review.yml at base 3f1c2ab`, `ci.yml (--config)`, or `no .td-review.yml at base 3f1c2ab`.
    public var file: String
    /// In key order.
    public var entries: [ConfigEntry]

    public init(file: String, entries: [ConfigEntry]) {
        self.file = file
        self.entries = entries
    }

    /// The header's lines: where the file came from, then each key, its value and source.
    public var lines: [String] {
        ["config (CF-1, CF-3): \(file); command line > config > profile defaults"]
            + entries.map { entry in
                let value = entry.values.isEmpty ? "none" : entry.values.joined(separator: ", ")
                return "  \(entry.key): \(value) (\(entry.source))"
            }
    }
}
