/// IN-2: an arm's key, a synthetic tree hash over its production revision's production partition,
/// its test revision's test partition, the EX-10 fingerprint and the tool version. Two arms (or two
/// runs) with equal keys built the same trees under the same environment with the same tool, so a
/// rebase that leaves both partitions unchanged keeps every key; a later cache (EX-15) keys on it.
/// Both partitions are of the package's own files. One beside it in the repository that its tests run isn't in the key
/// (E137), so a cache needs more than this.
public struct ArmKey: Hashable, Sendable, Codable {
    /// The arm's key.
    public var key: String
    /// The production partition's hash (``PartitionHashes/production`` of the production revision).
    public var production: String
    /// The test partition's hash (``PartitionHashes/test`` of the test revision).
    public var test: String

    /// Fingerprint fields the key leaves out: `channels` names what the arm read, which follows
    /// from its test tree and toolchain (both keyed already), as in EX-10's comparability check.
    public static let excludedFingerprintFields: Set<String> = ["channels"]

    /// How many hex digits the terminal and comment show.
    public static let shortLength = 12

    public init(key: String, production: String, test: String) {
        self.key = key
        self.production = production
        self.test = test
    }

    /// The key of an arm built from `production` and `test` under `fingerprint` by `tool` (e.g.
    /// `td-review 0.1.0 · profile swift 0.1.0-dev`).
    public init(production: String, test: String, fingerprint: EnvironmentFingerprint, tool: String) {
        var lines = ["td-review-arm-key 1", "production\u{0}\(production)", "test\u{0}\(test)"]
        let fields = fingerprint.fields
            .filter { !Self.excludedFingerprintFields.contains($0.name) }
            .sorted { $0.name < $1.name }
        lines += fields.map { "fingerprint\u{0}\($0.name)\u{0}\($0.value)" }
        lines.append("tool\u{0}\(tool)")
        self.init(
            key: ContentHash.sha256(lines.joined(separator: "\n") + "\n"), production: production, test: test
        )
    }

    /// The key of `arm` from its two revisions' partition hashes.
    public init(
        arm: Arm, base: PartitionHashes, head: PartitionHashes, fingerprint: EnvironmentFingerprint, tool: String
    ) {
        let code = arm.production == .base ? base : head
        let tests = arm.tests == .base ? base : head
        self.init(production: code.production, test: tests.test, fingerprint: fingerprint, tool: tool)
    }

    /// The first ``shortLength`` hex digits of `hash`.
    public static func short(_ hash: String) -> String {
        String(hash.prefix(shortLength))
    }
}
