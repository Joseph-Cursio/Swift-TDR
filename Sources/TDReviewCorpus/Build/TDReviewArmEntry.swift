/// One arm of TD-Review's report (`header.arms[]`, RP-5), read only for what buildability needs: its
/// status and detail, the build's diagnostics and bounded log (E93), and its repair (EX-4).
struct TDReviewArmEntry: Decodable, Hashable, Sendable {
    /// `R00`, `R01`, `R10` or `R11`.
    var arm: String
    /// `ran`, `build-failed`, `harness-incompatible`, `infra` or `not-run`.
    var status: String
    var statusDetail: String?
    var buildDiagnostics: [TDReviewIssue]?
    var buildLog: String?
    var repair: TDReviewRepair?
    /// EX-10: present when the arm's production revision resolved under the cutoff.
    var resolutionCutoff: String?
}
