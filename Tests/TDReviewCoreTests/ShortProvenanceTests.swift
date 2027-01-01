@testable import TDReviewCore
import Testing

/// RP-1, E136: the terminal's short provenance leaves out only what is known to be ordinary.
@Suite("The short provenance keeps whatever a run has of its own")
struct ShortProvenanceTests {
    private static func text(_ change: (inout MatrixReport) -> Void) throws -> String {
        var report = try LedgerGoldenTests.report()
        change(&report)
        return MatrixRenderer.text(report, all: false)
    }

    @Test("A disclosure is left out only if the profile calls it routine")
    func disclosures() throws {
        let text = try Self.text { report in
            report.disclosures = ["the same as ever", "R01's workspace did not rebuild as before"]
            report.routineDisclosures = ["the same as ever"]
        }
        #expect(!text.contains("the same as ever"))
        #expect(text.contains("  · R01's workspace did not rebuild as before\n"))
    }

    @Test("An arm that failed, was repaired or gated has its lines; the others only their count")
    func arms() throws {
        let text = try Self.text { report in
            report.arms[1].status = .buildFailed
            report.arms[1].statusDetail = "link error"
            report.arms[2].overlay = OverlaySummary(
                swapped: ["Tests/LedgerTests"], loosePaths: 0, emptied: [],
                gated: [GatedTarget(name: "Extra", reason: "target-missing")]
            )
        }
        #expect(text.contains("; tests read: R00 212, R11 214\n"))
        #expect(text.contains("  R01: build-failed (link error)\n"))
        #expect(text.contains("    HARNESS-INCOMPATIBLE: Extra (target-missing)\n"))
        #expect(!text.contains("tests swapped in"))
    }

    @Test("Arms that ran in different environments have all of both")
    func environments() throws {
        let text = try Self.text { report in
            report.arms[3].fingerprint = EnvironmentFingerprint(["toolchain": "Swift 6.5", "locale": "de_DE"])
        }
        #expect(text.contains("  R00 toolchain: Swift 6.4\n"))
        #expect(text.contains("  R11 locale: de_DE\n"))
    }

    @Test("Only the settings that somebody chose are listed, and why a rule is off if not for want of coverage")
    func settings() throws {
        let text = try Self.text { report in
            report.config = ConfigReport(file: ".td-review.yml at base 3f1c2ab", entries: [
                ConfigEntry(key: "repeat", values: ["5"], source: ".td-review.yml at base 3f1c2ab"),
                ConfigEntry(key: "watchdog", values: ["120"], source: ConfigEntry.profileDefault),
            ])
            report.findings?.disabled.append(DisabledRule(rules: [.u06], scope: "xctest rows", reason: "no skips"))
        }
        #expect(text.contains("    repeat: 5 (.td-review.yml at base 3f1c2ab)\n"))
        #expect(!text.contains("watchdog: "))
        #expect(text.contains("  · disabled (xctest rows): U6: no skips\n"))
    }

    @Test("The limits that every reader needs are in it")
    func limits() throws {
        let text = try Self.text { _ in }
        #expect(text.contains("  · \(MatrixRenderer.integrityLimit)\n"))
        #expect(text.contains("a serial run that confirms the changed results (EX-7)"))
        #expect(DenyList.violations(in: text).isEmpty)
    }

    @Test("If the machine slept, the one line on time says for how long")
    func asleep() throws {
        let text = try Self.text { report in
            report.timing = RunTiming(
                totalSeconds: 4_000, classificationSeconds: 1, findingsSeconds: 1, arms: [], headBuildTestSeconds: nil,
                suspendedSeconds: 3_750
            )
        }
        #expect(text.contains(": 4000.0 s, of which the machine slept 3750.0 s"))
    }
}
