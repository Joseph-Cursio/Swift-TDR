/// What one draw's build batches must share besides the toolchain line: the revid binary's
/// `--version` line and SHA-256, and the SHA-256 of the `revid.yml` every `revid pr` is passed.
struct TDReviewPins: Hashable, Sendable {
    /// The first line of `revid --version`.
    var version: String
    /// The binary's SHA-256.
    var binary: String
    /// `revid.yml`'s SHA-256.
    var config: String
}
