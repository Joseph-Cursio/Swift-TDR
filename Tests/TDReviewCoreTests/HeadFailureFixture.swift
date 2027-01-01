@testable import TDReviewCore

/// E100: arms and rows of runs whose head build failed (R11 build-failed), for the findings, rendering
/// and document tests.
enum HeadFailureFixture {
    private typealias Fixture = FindingsFixture

    /// custom-dump #166's R11 detail and deciding diagnostic.
    static let detail = "Package.swift does not build"
    static let diagnostic = IssueEvidence(
        location: IssueLocation(path: "Package.swift", line: 56, column: 8),
        message: "'treatAllWarnings(as:_:)' is unavailable"
    )
    /// SW-9's package-level drift, as custom-dump #166's hybrids read it.
    static let drift = "package-level manifest difference (SW-9): tools version"

    /// R11 build-failed with `detail` and `diagnostics`; the hybrids HARNESS-INCOMPATIBLE under drift.
    static func driftArms(detail: String = detail, diagnostics: [IssueEvidence] = [diagnostic]) -> [ArmResult] {
        [
            ArmResult(arm: .r00, status: .ran),
            ArmResult(arm: .r01, status: .harnessIncompatible, statusDetail: drift),
            ArmResult(arm: .r10, status: .harnessIncompatible, statusDetail: drift),
            ArmResult(arm: .r11, status: .buildFailed, statusDetail: detail, buildDiagnostics: diagnostics),
        ]
    }

    /// No drift: R10 is blocked by R11's failed build (it shares R11's workspace), R01 ran.
    static func blockedArms(detail: String = detail, diagnostics: [IssueEvidence] = [diagnostic]) -> [ArmResult] {
        [
            ArmResult(arm: .r00, status: .ran),
            ArmResult(arm: .r01, status: .ran),
            ArmResult(
                arm: .r10, status: .buildFailed, statusDetail: "R11 is build-failed, and R10 uses its workspace"
            ),
            ArmResult(arm: .r11, status: .buildFailed, statusDetail: detail, buildDiagnostics: diagnostics),
        ]
    }

    /// Tier 0 or 1: R11 build-failed, the arms outside the tier not run.
    static func tieredArms(_ tier: Tier) -> [ArmResult] {
        var arms = [
            ArmResult(arm: .r00, status: .ran),
            ArmResult(arm: .r11, status: .buildFailed, statusDetail: detail, buildDiagnostics: [diagnostic]),
        ]
        if tier == .one {
            arms.append(ArmResult(arm: .r01, status: .ran))
        }
        return arms
    }

    /// A findings context over `arms`, each given its IN-2 key so the report's document validates.
    static func context(_ arms: [ArmResult], tier: Tier = .two, baseBroken: String? = nil) -> FindingsContext {
        var context = Fixture.context(tier: tier, baseBroken: baseBroken)
        context.arms = arms.sorted { $0.arm < $1.arm }.map { arm in
            var keyed = arm
            keyed.key = keyed.key ?? ArmKeyFixture.key(arm.arm, fingerprint: arm.fingerprint)
            return keyed
        }
        return context
    }

    /// A Support-affected row as custom-dump #166's read: R00 PASS, the hybrids HARNESS-INCOMPATIBLE,
    /// R11 DNC(target).
    static func driftRow(_ name: String) -> MatrixRow {
        Fixture.row(
            .supportAffected,
            [
                .r00: .pass, .r01: .harnessIncompatible(reason: drift), .r10: .harnessIncompatible(reason: drift),
                .r11: .dncTarget,
            ],
            name: name
        )
    }
}
