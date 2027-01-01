/// IN-2: the two halves of a revision's tree an arm's key reads. An arm takes its production
/// partition from its production revision and its test partition from its test revision.
public enum TreePartition: String, CaseIterable, Hashable, Sendable, Codable {
    case production
    case test

    /// IN-2, §6.6: test, test-support and resource/snapshot paths make the test tree, the part a
    /// hybrid swaps in. Every other path (production, manifest, provider config, unclassified)
    /// stays with the production revision's export, so it keys the production partition: a
    /// change TD-Review cannot place still changes a key.
    public init(_ pathClass: PathClass) {
        switch pathClass {
        case .test, .testSupport, .resourceOrSnapshot:
            self = .test

        case .production, .manifest, .providerConfig, .other:
            self = .production
        }
    }
}
