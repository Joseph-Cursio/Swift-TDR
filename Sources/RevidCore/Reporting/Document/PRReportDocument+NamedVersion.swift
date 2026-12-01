public extension PRReportDocument {
    /// A tool or profile and its version.
    struct NamedVersion: Hashable, Sendable, Encodable {
        public var name: String
        public var version: String?
    }

    /// A commit and how it was chosen (`merge-base`, `HEAD`, `--base`).
    struct Commit: Hashable, Sendable, Encodable {
        public var sha: String
        public var selection: String
    }
}
