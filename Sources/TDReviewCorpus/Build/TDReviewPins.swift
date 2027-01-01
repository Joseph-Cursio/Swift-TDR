/// What one draw's build batches must share besides the toolchain line: the TD-Review binary's
/// `--version` line and SHA-256, and the SHA-256 of the `revid.yml` every `td-review pr` is passed.
struct TDReviewPins: Hashable, Sendable {
    /// The first line of `td-review --version`.
    var version: String
    /// The binary's SHA-256.
    var binary: String
    /// `revid.yml`'s SHA-256.
    var config: String
}
