/// The JSON document `td-review classify --format json` writes:
/// `{"schema_version": "0.1", "header": ..., "result": ...}`.
public struct ClassificationReport: Hashable, Sendable, Codable {
    /// The current schema version of this document.
    public static let currentSchemaVersion = "0.1"

    /// The document's schema version.
    public var schemaVersion: String
    /// Commits, package and tool version.
    public var header: ClassificationHeader
    /// Rows, changed paths, disclosures and warnings.
    public var result: ClassificationResult

    /// A report in the current schema version.
    public init(header: ClassificationHeader, result: ClassificationResult) {
        self.schemaVersion = Self.currentSchemaVersion
        self.header = header
        self.result = result
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case header, result
    }
}
