/// CF-2 (E60): what the known-flaky list did in one run, for the provenance (RP-1).
public struct KnownFlakyOutcome: Hashable, Sendable, Codable {
    /// Tests listed in the configuration.
    public var listed: Int
    /// Listed rows whose change of outcome became a note and left FI-10's k.
    public var demoted: Int
    /// Listed keys no row has, sorted: a typo, or a test the PR removed long ago.
    public var unmatched: [String]

    public init(listed: Int = 0, demoted: Int = 0, unmatched: [String] = []) {
        self.listed = listed
        self.demoted = demoted
        self.unmatched = unmatched
    }
}
