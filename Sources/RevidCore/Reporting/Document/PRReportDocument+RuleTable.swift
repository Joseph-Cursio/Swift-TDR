public extension PRReportDocument {
    /// RP-1, NZ-4: the rule table's fingerprint and whether its rules are measured.
    struct RuleTableEntry: Hashable, Sendable, Encodable {
        /// SHA-256 of the rule catalogue, first 12 hex digits.
        public var fingerprint: String
        /// False until SM-1 runs (NZ-4).
        public var measured: Bool
    }
}
