/// E100: R11's own build failed (`build-failed`, EX-4), with the arms on head code that failed with it
/// (R10 when it was blocked, sharing R11's workspace). The status covers more than a change the PR made:
/// a failure that depends on the toolchain, a build the watchdog stopped and a failed resolution read
/// `build-failed` too, so the headline reports the status detail and nothing more.
public struct HeadBuildFailure: Hashable, Sendable, Codable {
    /// The build-failed arms whose production is head, in arm order: `[R11]` or `[R10, R11]`.
    public var arms: [Arm]
    /// R11's status detail, e.g. `Package.swift does not build`.
    public var detail: String
    /// R11's deciding diagnostic: the first entry of its build diagnostics, which the profile puts
    /// first (E100), or `nil` when the build left none.
    public var diagnostic: IssueEvidence?

    /// The failure `arms` show, or `nil` unless R11 is build-failed. A hybrid whose own build fails
    /// stays HARNESS-INCOMPATIBLE (EX-3), and R00 is B1's (EX-13).
    public init?(_ arms: [ArmResult]) {
        guard let head = arms.first(where: { $0.arm == .r11 }), head.status == .buildFailed else {
            return nil
        }
        self.arms = arms.filter { $0.arm.production == .head && $0.status == .buildFailed }.map(\.arm).sorted()
        detail = head.statusDetail ?? "the build failed"
        diagnostic = head.buildDiagnostics.first
    }

    /// RP-2's head line: `Head build failed (R11 build-failed): <detail>; no change of outcome is counted`.
    public var line: String {
        "\(label): \(detail); no change of outcome is counted"
    }

    /// `Head build failed (R10, R11 build-failed)`: built from arm names only.
    public var label: String {
        "Head build failed (\(arms.map(\.rawValue).joined(separator: ", ")) build-failed)"
    }

    /// The deciding diagnostic as the provenance writes one: `path:line:column: message`.
    public var diagnosticLine: String? {
        diagnostic.map { issue in (issue.location.map { "\($0.description): " } ?? "") + issue.message }
    }
}
