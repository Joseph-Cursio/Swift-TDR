import Foundation
@testable import TDReviewCorpus
import Testing

@Suite("corpus build: status and causes from hand-written td-review pr --tier 0 documents (RP-5 wire names)")
struct BuildEntryReaderTests {
    private typealias Fixture = TDReviewReportFixtures

    private static func entry(_ data: Data, exit: Int32 = 0, stderr: String = "") -> BuildEntry {
        let result = Fixture.result(data, exit: exit, stderr: stderr)
        return BuildEntryReader.entry(id: "owner/repo#7", cutoff: "2025-03-14", result: result)
    }

    @Test("NFR-9, E116: TD-Review's own warning is never the evidence; its error line is")
    func warningIsNotEvidence() {
        let warning = "warning: td-review pr builds and runs the code of both commits (base a, head b)\n"
        let error = "error: no Package.swift at . in base or head (D23)"
        let failed = Self.entry(Data(), exit: 2, stderr: warning + error + "\n")
        #expect(failed.evidenceBase == error)
        #expect(failed.evidenceHead == failed.evidenceBase)
        #expect(Self.entry(Data(), exit: 1, stderr: warning).evidenceBase
            == "TD-Review exited 1 and its JSON report did not read")
        let trapped = Self.entry(Data(), exit: 1, stderr: warning + "Illegal instruction\n")
        #expect(trapped.evidenceBase == "Illegal instruction")
    }

    @Test("Both builds ran without repair: builds, no cause, the cutoff recorded")
    func builds() {
        let entry = Self.entry(Fixture.builds)
        #expect(entry == BuildEntry(
            id: "owner/repo#7", status: .builds, exitCode: 0, cutoff: "2025-03-14",
            repairedFilesBase: nil, repairedFilesHead: nil
        ))
    }

    @Test("E81: a side whose cutoff could not be met still builds and records cutoff-failed")
    func unmetCutoffBuilds() {
        let lines = [
            "4 symbolic link(s) were skipped (D20)",
            "head resolved: cutoff 2025-03-14 (no Package.resolved)",
            "head pins under the cutoff: swift-nio 2.40.0 (EX-10)",
            "head: cutoff 2025-03-14 could not be met for swift-nio: no version tagged by then satisfied the manifests "
                + "within 3 rounds, so they keep the version SwiftPM chose (EX-10)",
        ]
        let arms = [Fixture.arm("R00"), Fixture.arm("R11", cutoff: "2025-03-14")]
        let data = Fixture.document(arms: arms, disclosures: lines)
        let entry = Self.entry(data)
        #expect(entry.status == .builds)
        #expect(entry.causeBase == nil)
        #expect(entry.causeHead == .cutoffFailed)
        #expect(entry.evidenceHead == lines[3])
        #expect(entry.resolutionDisclosures == Array(lines.dropFirst()))
    }

    @Test("SW-11: compile repair at the base is builds-with-repair with the repaired file's diagnostic as cause")
    func buildsWithRepair() {
        let file = "Tests/CasePathsTests/DeprecatedTests.swift"
        let detail = "\(file):12: type 'AnyCasePath<Root, Value>' has no member 'case'"
        let data = Fixture.document(
            arms: [Fixture.arm("R00", repair: Fixture.repair(excluded: [file])), Fixture.arm("R11")],
            rows: [Fixture.dncRow("R00", file: file, details: [detail])]
        )
        let entry = Self.entry(data)
        #expect(entry.status == .buildsWithRepair)
        #expect(entry.causeBase == .compilerOrLanguage)
        #expect(entry.evidenceBase == detail)
        #expect(entry.repairedFilesBase == 1)
        #expect(entry.causeHead == nil)
        let repaired = Fixture.arm("R11", repair: Fixture.repair(excluded: [file]))
        let bare = Fixture.document(arms: [Fixture.arm("R00"), repaired])
        #expect(Self.entry(bare).evidenceHead == "compile repair excluded \(file) (EX-4)")
        let firstResolve = "head has no Package.resolved; cutoff 2025-03-14 not applied: swift package resolve "
            + "failed, so the build resolved dependencies itself (EX-10)"
        let unresolved = Self.entry(Fixture.document(arms: [Fixture.arm("R00"), repaired], disclosures: [firstResolve]))
        #expect(unresolved.causeHead == .cutoffFailed)
        #expect(unresolved.evidenceHead == firstResolve)
        let unchanged = Fixture.arm("R00", repair: Fixture.repair(excluded: []))
        let empty = Fixture.document(arms: [unchanged, Fixture.arm("R11")])
        #expect(Self.entry(empty).status == .builds)
    }

    @Test("EX-13: a base that does not build on a sending error is base-broken, compiler-or-language")
    func baseBroken() {
        let path = "Sources/AsyncAlgorithms/AsyncChannel.swift"
        let base = Fixture.arm(
            "R00", status: "build-failed", detail: "\(path) does not build",
            diagnostics: [Fixture.diagnostic(path, line: 40, column: 12, "sending 'element' risks causing data races")],
            log: "Building for debugging...\n\(path):40:12: error: sending 'element' risks causing data races"
        )
        let data = Fixture.document(arms: [base, Fixture.arm("R11")], baseBroken: "the base does not build")
        let entry = Self.entry(data)
        #expect(entry.status == .baseBroken)
        #expect(entry.causeBase == .compilerOrLanguage)
        #expect(entry.evidenceBase == "\(path):40:12: error: sending 'element' risks causing data races")
        #expect(entry.causeHead == nil)
    }

    @Test("E100: a head manifest calling treatAllWarnings(as:) is head-broken, compiler-or-language")
    func headBroken() {
        let head = Fixture.arm(
            "R11", status: "build-failed", detail: "Package.swift does not build",
            diagnostics: [
                Fixture.diagnostic("Package.swift", line: 56, column: 8, "'treatAllWarnings(as:_:)' is unavailable"),
            ],
            log: "<run>/head/workspace/Package.swift:56:8: error: 'treatAllWarnings(as:_:)' is unavailable\n"
                + "error: 'workspace': Invalid manifest"
        )
        let data = Fixture.document(arms: [Fixture.arm("R00"), head], headBroken: "Package.swift does not build")
        let entry = Self.entry(data)
        #expect(entry.status == .headBroken)
        #expect(entry.causeHead == .compilerOrLanguage)
        #expect(entry.evidenceHead == "Package.swift:56:8: error: 'treatAllWarnings(as:_:)' is unavailable")
    }

    @Test("A resolution failure at both sides is both-broken, dependency-resolution from the build log")
    func bothBrokenResolution() {
        let log = "Fetching https://github.com/owner/dep.git\n"
            + "error: Failed to clone repository https://github.com/owner/dep.git:\n    fatal: repository not found"
        let arms = ["R00", "R11"].map {
            Fixture.arm(
                $0, status: "build-failed", detail: "the workspace did not build after repair", log: log,
                repair: Fixture.repair(excluded: [], failedTargets: [("DepTests", "no location")])
            )
        }
        let entry = Self.entry(Fixture.document(arms: arms))
        #expect(entry.status == .bothBroken)
        #expect(entry.causeBase == .dependencyResolution)
        #expect(entry.causeHead == .dependencyResolution)
        #expect(entry.evidenceHead == "error: Failed to clone repository https://github.com/owner/dep.git:")
        #expect(entry.repairedFilesBase == 0)
    }

    @Test("A head importing UIKit is head-broken, platform")
    func platform() {
        let head = Fixture.arm(
            "R11", status: "build-failed", detail: "Sources/App/View.swift does not build",
            diagnostics: [Fixture.diagnostic("Sources/App/View.swift", line: 1, column: 8, "no such module 'UIKit'")]
        )
        let entry = Self.entry(Fixture.document(arms: [Fixture.arm("R00"), head]))
        #expect(entry.causeHead == .platform)
    }

    @Test("RP-8: exit 2 is tool-error with standard error's first line, scrubbed")
    func exitTwo() {
        let stderr = "\nerror: no Package.swift at /Users/someone/clones/1 at either revision (D23)\nmore"
        let entry = Self.entry(Data(), exit: 2, stderr: stderr)
        #expect(entry.status == .toolError)
        #expect(entry.exitCode == 2)
        #expect(entry.evidenceBase == "error: no Package.swift at <abs>/1 at either revision (D23)")
        #expect(entry.evidenceHead == entry.evidenceBase)
    }

    @Test("RP-8, E13: exit 3 is infra with the INFRA arm's detail")
    func exitThree() {
        let detail = "the build failed and submodule(s) Vendor/lib could not be written"
        let data = Fixture.document(arms: [Fixture.arm("R00", status: "infra", detail: detail), Fixture.arm("R11")])
        let entry = Self.entry(data, exit: 3)
        #expect(entry.status == .infra)
        #expect(entry.evidenceBase == detail)
        #expect(entry.evidenceHead == nil)
        #expect(entry.causeBase == nil)
        #expect(Self.entry(Data("not json".utf8), exit: 3).status == .infra)
    }

    @Test("A report that does not read, an unexpected exit or a missing arm is tool-error")
    func toolErrors() {
        let garbage = Self.entry(Data("{".utf8))
        #expect(garbage.status == .toolError)
        #expect(garbage.evidenceBase == "TD-Review exited 0 and its JSON report did not read")
        let killed = Self.entry(Fixture.builds, exit: 137)
        #expect(killed.status == .toolError)
        #expect(killed.evidenceBase == "TD-Review exited 137")
        let missing = Self.entry(Fixture.document(arms: [Fixture.arm("R00")]))
        #expect(missing.status == .toolError)
        #expect(missing.evidenceHead == "the report has no arm R11")
    }

    /// The base side's cause and evidence when R00 failed with `diagnostics`.
    private static func baseReading(_ diagnostics: [String]) -> (BuildCause?, String?) {
        let base = Fixture.arm(
            "R00", status: "build-failed", detail: "the workspace did not build after repair", diagnostics: diagnostics
        )
        let entry = Self.entry(Fixture.document(arms: [base, Fixture.arm("R11")]))
        return (entry.causeBase, entry.evidenceBase)
    }

    @Test("Unlocated build errors are not compiler-or-language: a link failure or a git error is other")
    func unlocatedDiagnostics() {
        let link = Self.baseReading([Fixture.unlocated("the link failed")])
        #expect(link.0 == .other)
        #expect(link.1 == "the link failed")
        let git = Self.baseReading([Fixture.unlocated("error: terminated(128): git -C x checkout abc")])
        #expect(git.0 == .other)
        let resolution = Self.baseReading([
            Fixture.unlocated("error: Dependencies could not be resolved because root depends on 'x' 1.0.0..<2.0.0."),
        ])
        #expect(resolution.0 == .dependencyResolution)
        let located = Self.baseReading([
            Fixture.diagnostic("Sources/A/A.swift", line: 3, column: 5, "cannot find 'f' in scope"),
            Fixture.unlocated("the link failed"),
        ])
        #expect(located.0 == .compilerOrLanguage)
        #expect(located.1 == "Sources/A/A.swift:3:5: error: cannot find 'f' in scope")
    }

    @Test("A TD-Review killed by a signal is tool-error with no exit code, never RP-8's 2 or 3")
    func signals() {
        for signal: Int32 in [2, 3, 11] {
            var result = Fixture.result(Fixture.builds, exit: signal, stderr: "")
            result.signal = signal
            let entry = BuildEntryReader.entry(id: "owner/repo#7", cutoff: "2025-03-14", result: result)
            #expect(entry.status == .toolError, "\(signal)")
            #expect(entry.exitCode == nil)
            #expect(entry.evidenceBase == "TD-Review was killed by signal \(signal)")
            #expect(entry.causeBase == nil && entry.causeHead == nil)
        }
    }

    @Test("A test that repair left out of its file counts its file as repaired (E145)")
    func leftOutTest() throws {
        let round = "{\"excluded\": [], \"left_out\": [{\"test\": \"T/a()\", \"file\": \"Tests/T/A.swift\"}]}"
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let json = Data("{\"rounds\": [\(round)], \"failed_targets\": []}".utf8)
        let repair = try decoder.decode(TDReviewRepair.self, from: json)
        #expect(repair.repaired && repair.excludedFiles == 1)
    }
}
