@testable import TDReviewCore
import Testing

/// FI-1, E37 and E100: which of B1, H1 and the gate names an Indeterminate row.
@Suite("FI-1, E37, E100: the primary among B1, H1 and the gate")
struct PrimarySelectorTests {
    private static func finding(_ rule: RuleID, arms: [Arm] = []) -> Finding {
        var made = Finding(rule: rule, level: .indeterminate, title: rule.rawValue, whyFlagged: "f", whyBenign: "b")
        made.evidence = arms.map { EvidenceCell(arm: $0, outcome: "\($0.rawValue) DNC(target)") }
        return made
    }

    private static let base = finding(.b01)
    private static let harness = finding(.h01, arms: [.r01])
    private static let gateHead = finding(.gate, arms: [.r11])
    private static let gateOther = finding(.gate, arms: [.r01])

    @Test("E100: B1, then a gate naming a build-failed head arm, then H1, then any other gate")
    func headRanking() {
        let failed: Set<Arm> = [.r10, .r11]
        let select = { (findings: [Finding]) in
            PrimarySelector.select(findings, stoppedLevels: [], buildFailed: failed)
        }
        #expect(select([Self.harness, Self.gateHead, Self.base]) == .b01)
        #expect(select([Self.harness, Self.gateHead]) == .gate)
        #expect(select([Self.harness, Self.gateOther]) == .h01)
        #expect(select([Self.gateOther]) == .gate)
        #expect(PrimarySelector.rank(Self.base, buildFailed: failed) == 0)
        #expect(PrimarySelector.rank(Self.gateHead, buildFailed: failed) == 1)
        #expect(PrimarySelector.rank(Self.harness, buildFailed: failed) == 2)
        #expect(PrimarySelector.rank(Self.gateOther, buildFailed: failed) == 3)
    }

    @Test("E37: without a build-failed head arm the order is B1, H1, then the gate")
    func e37Order() {
        let select = { (findings: [Finding]) in PrimarySelector.select(findings, stoppedLevels: []) }
        #expect(select([Self.harness, Self.gateHead, Self.base]) == .b01)
        #expect(select([Self.gateHead, Self.harness]) == .h01)
        #expect(select([Self.gateOther]) == .gate)
        #expect(select([]) == .z01)
    }

    @Test("E37's ceiling picks the best gate-type finding by the same order")
    func ceiling() {
        var matched = Finding(rule: .u01, level: .neutral, title: "Held", whyFlagged: "f", whyBenign: "b")
        matched.evidence = []
        let findings = [matched, Self.harness, Self.gateHead]
        #expect(PrimarySelector.select(findings, stoppedLevels: [.suspicious], buildFailed: [.r11]) == .gate)
        #expect(PrimarySelector.select(findings, stoppedLevels: [.suspicious]) == .h01)
        #expect(PrimarySelector.select(findings, stoppedLevels: []) == .u01)
    }
}
