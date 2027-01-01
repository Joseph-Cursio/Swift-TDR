/// RP-1's lines for the findings engine (NO-4, EX-1, WL-1, CF-2, NO-6, NZ-4).
public enum FindingsProvenance {
    /// RP-1: the coverage, disabled-rule, linkage and rule-table lines, in display order.
    public static func lines(_ findings: FindingsReport, linkage: LinkageReport?) -> [String] {
        var lines = ["coverage: none"]
        lines += findings.disabled.map(disabledLine)
        lines.append(linkageLine(linkage))
        lines += linkage?.disclosures ?? []
        lines += knownFlakyLines(findings.knownFlaky)
        lines += [
            "NO-6 not built: CR1 and FLAKY labels do not separate redrawn inputs",
            "failure sites: an issue inside a helper function reads outside (E8), so a new test that fails in an "
                + "assertion helper reads N1i, not N1",
            "C4 threshold: more than 2 changed outcomes outside the touched modules (illustrative, CF-1 later)",
        ]
        lines += exceptionLines(findings)
        lines.append("\(RowVerdict.unconfirmed): EX-7's serial confirmation is not built, so no flip is confirmed")
        lines.append("rule table: sha256 \(findings.tableFingerprint) · every rule unmeasured (SM-1 not run, NZ-4)")
        return lines
    }

    static func disabledLine(_ disabled: DisabledRule) -> String {
        let scope = disabled.scope == "all" ? "" : " (\(disabled.scope))"
        return "disabled\(scope): \(disabled.rules.map(\.rawValue).joined(separator: ", ")): \(disabled.reason)"
    }

    /// What the engine couldn't judge as usual in this run.
    static func exceptionLines(_ findings: FindingsReport) -> [String] {
        var lines: [String] = []
        if findings.removedTargetRows > 0 {
            lines.append("deleted test targets: their \(findings.removedTargetRows) dropped test(s) read "
                + "HARNESS-INCOMPATIBLE in R10 (SW-9), so H1, not an X-rule, judges them")
        }
        if findings.s4Excluded > 0 {
            lines.append("S4 excluded on \(findings.s4Excluded) randomised row(s) (§12.6)")
        }
        return lines
    }

    /// CF-2 (E60): how many tests are listed, how many flips became notes, and listed keys no
    /// row has.
    static func knownFlakyLines(_ outcome: KnownFlakyOutcome) -> [String] {
        guard outcome.listed > 0 else {
            return ["known-flaky list (CF-2): none configured; no transition is demoted"]
        }
        let listed = "known-flaky list (CF-2): \(outcome.listed) test(s) listed; \(outcome.demoted) change(s) of "
            + "outcome read as notes and are not counted in k"
        var lines = [listed]
        if !outcome.unmatched.isEmpty {
            lines.append("known-flaky list (CF-2): no row has " + outcome.unmatched.joined(separator: ", "))
        }
        return lines
    }

    static func linkageLine(_ linkage: LinkageReport?) -> String {
        switch linkage?.state {
        case .built:
            let hunks = linkage?.hunks.count ?? 0
            return "linkage: [static] by name through the test body, its context, its helpers and "
                + "the tests it calls; no index, may over-link (WL-1); "
                + "[stack] unavailable (stack_frames false); \(hunks) production hunk(s)"

        case .notBuilt(let reason):
            return "linkage: not built (\(reason))"

        case nil:
            return "linkage: not built"
        }
    }
}
