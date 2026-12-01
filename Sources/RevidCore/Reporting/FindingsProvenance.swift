/// RP-1's lines for the findings engine (NO-4, EX-1, WL-1, CF-2, NO-6, NZ-4).
public enum FindingsProvenance {
    /// RP-1: the coverage, disabled-rule, linkage and rule-table lines, in display order.
    public static func lines(_ findings: FindingsReport, linkage: LinkageReport?) -> [String] {
        var lines = ["coverage: none"]
        lines += findings.disabled.map { disabled in
            let scope = disabled.scope == "all" ? "" : " (\(disabled.scope))"
            return "disabled\(scope): \(disabled.rules.map(\.rawValue).joined(separator: ", ")): \(disabled.reason)"
        }
        lines.append(linkageLine(linkage))
        lines += linkage?.disclosures ?? []
        lines += [
            "known-flaky list (CF-2): not built; no transition is demoted",
            "NO-6 not built: CR1 and FLAKY labels do not separate redrawn inputs",
            "failure sites: an issue inside a helper function reads outside (E8), so a new test that fails in an "
                + "assertion helper reads N1i, not N1",
            "C4 threshold: more than 2 changed outcomes outside the touched modules (illustrative, CF-1 later)",
        ]
        if findings.removedTargetRows > 0 {
            lines.append("deleted test targets: their \(findings.removedTargetRows) dropped test(s) read "
                + "HARNESS-INCOMPATIBLE in R10 (SW-9), so H1, not an X-rule, judges them")
        }
        if findings.s4Excluded > 0 {
            lines.append("S4 excluded on \(findings.s4Excluded) randomised row(s) (§12.6)")
        }
        lines.append("unconfirmed (parallel): EX-7's serial confirmation is not built, so no flip is confirmed")
        lines.append("rule table: sha256 \(findings.tableFingerprint) · every rule unmeasured (SM-1 not run, NZ-4)")
        return lines
    }

    static func linkageLine(_ linkage: LinkageReport?) -> String {
        switch linkage?.state {
        case .built:
            let hunks = linkage?.hunks.count ?? 0
            return "linkage: [static] by name through the test body, its context and test-support helpers; no index, "
                + "may over-link (WL-1); [stack] unavailable (stack_frames false); \(hunks) production hunk(s)"

        case .notBuilt(let reason):
            return "linkage: not built (\(reason))"

        case nil:
            return "linkage: not built"
        }
    }
}
