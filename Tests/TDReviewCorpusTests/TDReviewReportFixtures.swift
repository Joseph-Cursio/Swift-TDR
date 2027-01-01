import Foundation
@testable import TDReviewCorpus

/// Minimal `td-review pr --format json` documents written by hand with the real wire names
/// (docs/schema/td-review-pr.schema.json, `PRReportDocument`): only the fields buildability reads, plus
/// the required top-level arrays.
enum TDReviewReportFixtures {
    static func quoted(_ text: String) -> String {
        let data = (try? JSONEncoder().encode(text)) ?? Data("\"\"".utf8)
        return String(bytes: data, encoding: .utf8) ?? "\"\""
    }

    static func arm(
        _ name: String,
        status: String = "ran",
        detail: String? = nil,
        diagnostics: [String] = [],
        log: String? = nil,
        repair: String? = nil,
        cutoff: String? = nil
    ) -> String {
        var fields = [
            "\"arm\": \(quoted(name))", "\"status\": \(quoted(status))", "\"channels\": []", "\"fingerprint\": []",
            "\"tests_read\": 0", "\"isolated_reruns\": 0", "\"unreproduced_crash\": false", "\"warnings\": []",
            "\"build_diagnostics\": [\(diagnostics.joined(separator: ", "))]", "\"key\": \"k\"",
            "\"production_key\": \"p\"", "\"test_key\": \"t\"",
        ]
        if let detail {
            fields.append("\"status_detail\": \(quoted(detail))")
        }
        if let log {
            fields.append("\"build_log\": \(quoted(log))")
        }
        if let repair {
            fields.append("\"repair\": \(repair)")
        }
        if let cutoff {
            fields.append("\"resolution_cutoff\": \(quoted(cutoff))")
        }
        return "{" + fields.joined(separator: ", ") + "}"
    }

    static func diagnostic(_ path: String, line: Int, column: Int, _ message: String) -> String {
        "{\"location\": {\"path\": \(quoted(path)), \"line\": \(line), \"column\": \(column)}, "
            + "\"message\": \(quoted(message)), \"details\": [], \"provenance\": \"tool-generated\"}"
    }

    /// A `build_diagnostics` item without a location, as TD-Review writes SwiftPM's unlocated `error:` lines
    /// and its synthetic "the link failed".
    static func unlocated(_ message: String) -> String {
        "{\"message\": \(quoted(message)), \"details\": [], \"provenance\": \"tool-generated\"}"
    }

    static func repair(excluded: [String], failedTargets: [(String, String)] = []) -> String {
        let files = excluded.map(quoted).joined(separator: ", ")
        let round = "{\"number\": 1, \"excluded\": [\(files)], \"diagnostics\": \(excluded.count)}"
        let rounds = excluded.isEmpty ? "" : round
        let failed = failedTargets.map { "{\"target\": \(quoted($0.0)), \"reason\": \(quoted($0.1))}" }
        return "{\"rounds\": [\(rounds)], \"failed_targets\": [\(failed.joined(separator: ", "))]}"
    }

    /// A row whose `arm` cell is DNC(unit) with the compiler diagnostics `details`.
    static func dncRow(_ arm: String, file: String, details: [String]) -> String {
        let issue = "{\"location\": {\"path\": \(quoted(file)), \"line\": 3}, "
            + "\"message\": \"the test did not compile in this workspace and was left out (EX-4)\", "
            + "\"details\": [\(details.map(quoted).joined(separator: ", "))], \"provenance\": \"tool-generated\"}"
        let cell = "{\"outcome\": {\"kind\": \"DNC(unit)\"}, \"label\": \"DNC(unit)\", \"run\": \"full\", "
            + "\"provenance\": \"tool-generated\", \"issues\": [\(issue)], \"instrumented\": false}"
        let other = "{\"outcome\": {\"kind\": \"PASS\"}, \"label\": \"PASS\", \"run\": \"full\", "
            + "\"provenance\": \"tool-generated\", \"issues\": [], \"instrumented\": false}"
        return "{\"class\": \"unchanged\", \"cells\": {\(quoted(arm)): \(cell), \"R99\": \(other)}}"
    }

    static let timing = """
        {"arms": [{"arm": "R00", "seconds": 12.5}], "classification_seconds": 0.25, "findings_seconds": 0,
        "head_build_test_seconds": 30.125, "total_seconds": 61.75}
        """

    static func document(
        arms: [String],
        disclosures: [String] = [],
        baseBroken: String? = nil,
        headBroken: String? = nil,
        rows: [String] = [],
        timing: String? = nil
    ) -> Data {
        var headline = ["\"total\": 0", "\"changed_by_level\": []", "\"level_counts\": []", "\"held\": 0"]
        if let baseBroken {
            headline.append("\"base_broken\": \(quoted(baseBroken))")
        }
        if let headBroken {
            headline.append("\"head_broken\": \(quoted(headBroken))")
        }
        var top = [
            "\"schema_version\": \"1.5\"",
            "\"header\": {\"arms\": [\(arms.joined(separator: ", "))], "
                + "\"disclosures\": [\(disclosures.map(quoted).joined(separator: ", "))], \"warnings\": []}",
            "\"headline\": {\(headline.joined(separator: ", "))}",
            "\"rows\": [\(rows.joined(separator: ", "))]", "\"run_findings\": []", "\"groups\": []", "\"hunks\": []",
            "\"changed_paths\": []",
        ]
        if let timing {
            top.append("\"timing\": \(timing)")
        }
        return Data(("{" + top.joined(separator: ", ") + "}\n").utf8)
    }

    static func result(_ data: Data, exit: Int32 = 0, stderr: String = "") -> TDReviewRunResult {
        TDReviewRunResult(exitCode: exit, stdout: data, stderr: stderr, wallSeconds: 1.5)
    }

    static func output(_ data: Data, exit: Int32 = 0, stderr: String = "") -> CommandOutput {
        CommandOutput(exitStatus: exit, stdout: data, stderr: stderr)
    }

    /// A report where both builds ran without repair.
    static var builds: Data {
        document(arms: [arm("R00"), arm("R01", status: "not-run"), arm("R10", status: "not-run"), arm("R11")])
    }
}
