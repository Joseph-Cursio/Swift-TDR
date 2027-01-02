import Foundation

/// FI-6: turns a matched rule into a finding, with its texts, evidence, links and where to look.
public struct FindingBuilder: Sendable {
    public var context: RowContext
    public var flags: CapabilityFlags
    /// The row's where-to-look entries (WL-1), shared by its findings.
    public var whereToLook: [WhereToLook]

    public init(context: RowContext, flags: CapabilityFlags, whereToLook: [WhereToLook]) {
        self.context = context
        self.flags = flags
        self.whereToLook = whereToLook
    }

    /// Rules whose P cells may be skips on a lossy channel (FI-10's "passed-or-skipped").
    static let passRules: Set<RuleID> = [.u01, .n03, .m01, .m02, .m2s, .x02]

    public func make(_ matched: MatchedRule) -> Finding {
        let spec = matched.rule.spec
        var finding = Finding(
            rule: spec.id, level: matched.level, title: title(spec), whyFlagged: spec.text.whyFlagged,
            whyBenign: whyBenign(spec)
        )
        finding.evidence = matched.alternative.arms.map { arm in
            EvidenceCell(arm: arm, outcome: context.row.outcome(arm)?.label ?? "·")
        }
        if spec.id == .h01 {
            finding.reason = finding.evidence.map { "\($0.arm.rawValue) \($0.outcome)" }.joined(separator: " · ")
            return finding
        }
        if spec.id == .x1r, let replacement = context.cross.replacement {
            finding.links = replacement
        }
        if let escalation = context.cross.raised(spec), matched.level == escalation.level {
            finding.escalation = context.cross.escalations[escalation.condition]
        }
        finding.whereToLook = spec.id == .x03 ? diagnosticWhere() : whereToLook
        finding.annotations = annotations(spec.id, arms: matched.alternative.arms)
        finding.remarks = remarks(spec.id)
        return finding
    }

    private func title(_ spec: RuleSpec) -> String {
        if let title = spec.text.titleBesideUnprovenTest, !context.cross.unprovenTests.isEmpty {
            return title
        }
        guard spec.titleDetail else {
            return spec.text.title
        }
        if context.row.changeClass == .expectationRerecorded {
            return spec.text.title + " (rerecorded)"
        }
        switch context.editKind {
        case .input: return spec.text.title + " (input)"
        case .assertive(let direction): return spec.text.title + " (\(direction.rawValue))"
        default: return spec.text.title
        }
    }

    /// N3 on a randomised row names its trial budgets: "(n shown)" (TQ-1, §7.7). On any other, what the rule says of
    /// a property is left out (E136).
    private func whyBenign(_ spec: RuleSpec) -> String {
        guard spec.id == .n03 else {
            return spec.text.whyBenign
        }
        guard context.row.facts.isRandomised else {
            return String(spec.text.whyBenign.prefix { $0 != "," })
        }
        let budgets = TrialBudgets.text(context.row.facts.trialBudgets)
        return spec.text.whyBenign.replacingOccurrences(of: "n trials (n shown)", with: "\(budgets) trials")
    }

    /// X3: the hunks its diagnostics name. Without linkage nothing was matched, so the entry says
    /// so; with linkage but no diagnostics recorded, the row's own entries stand. The files of the row's
    /// changed helpers (E106) stay first.
    private func diagnosticWhere() -> [WhereToLook] {
        let helperFiles = whereToLook.filter(\.isHelperFile)
        guard !whereToLook.contains(.linkageNotBuilt) else {
            return helperFiles + [.linkageNotBuilt]
        }
        guard let hunks = context.cross.diagnosticHunks else {
            return whereToLook
        }
        return helperFiles + (hunks.isEmpty ? [.diagnosticsNameNoChangedSymbol] : hunks.map { .diagnosticHunk($0) })
    }

    private func annotations(_ rule: RuleID, arms: [Arm]) -> [String] {
        var notes: [String] = []
        if Self.passRules.contains(rule), !flags.reportsSkipped {
            notes.append("passed-or-skipped (\(context.row.framework))")
        }
        if rule == .n1i, !flags.assertionSite {
            notes.append("failure site not reported on this channel (NO-4)")
        }
        if rule == .u07, context.row.outcome(.r11) == .xpass {
            notes.append("the test fails now: remove its withKnownIssue")
        }
        if rule != .n07, arms.contains(.r11), context.view(.r11) == .xfail(.newCodeOnly) {
            notes.append("a known issue not seen on the old code")
        }
        return notes.sorted()
    }

    /// The test target that the row's test was in, if it is in another one now.
    private var formerModule: [String] {
        let row = context.row
        return [row.baseKey ?? row.key].map(\.module).filter { $0 != row.key.module }
    }

    private func remarks(_ rule: RuleID) -> [FindingRemark] {
        let cross = context.cross
        func remark(_ label: String, _ tests: [TestKey]) -> FindingRemark? {
            FindingRemark(label, tests.map(\.description))
        }
        let remarks: [FindingRemark?] = switch rule {
        case .m02:
            [FindingRemark("the check may now be in", context.row.facts.checksMovedInto, limit: 3)]

        case .n03:
            [remark("may replace", cross.mayReplace)]

        case .x01:
            [remark("passes on the old code too:", cross.unprovenTests)]

        case .x02:
            [remark("may be replaced by", cross.mayBeReplacedBy), remark("its body may now run in", cross.mayRunIn)]

        case .x06:
            // A test that moved, and is switched off in its new target, is listed under that one's name.
            [FindingRemark("it was in", formerModule)]

        default:
            []
        }
        return remarks.compactMap(\.self)
    }
}
