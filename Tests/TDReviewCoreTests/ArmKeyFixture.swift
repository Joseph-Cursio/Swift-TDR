@testable import TDReviewCore

/// IN-2 keys for hand-built arms: fixed partition hashes per revision, keyed as the pipeline keys
/// an arm (``ArmKey/init(arm:base:head:fingerprint:tool:)``).
enum ArmKeyFixture {
    static let tool = "td-review 0.1.0 · profile swift 0.1.0-dev"

    static let base = PartitionHashes(
        production: ContentHash.sha256("base production"), test: ContentHash.sha256("base tests")
    )

    static let head = PartitionHashes(
        production: ContentHash.sha256("head production"), test: ContentHash.sha256("head tests")
    )

    /// `arm`'s key under `fingerprint`; `head` defaults to a head whose two partitions both differ.
    static func key(_ arm: Arm, fingerprint: EnvironmentFingerprint, head: PartitionHashes = head) -> ArmKey {
        ArmKey(arm: arm, base: base, head: head, fingerprint: fingerprint, tool: tool)
    }
}
