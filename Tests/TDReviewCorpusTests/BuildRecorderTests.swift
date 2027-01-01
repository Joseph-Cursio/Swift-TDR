import Foundation
@testable import TDReviewCorpus
import Testing

@Suite("corpus build: serial revid runs, resumable records, toolchain pinning and evaluation opening")
struct BuildRecorderTests {
    private typealias Fixture = TDReviewReportFixtures

    static var headBroken: CommandOutput {
        let head = Fixture.arm(
            "R11", status: "build-failed", detail: "Package.swift does not build",
            diagnostics: [
                Fixture.diagnostic("Package.swift", line: 56, column: 8, "'treatAllWarnings(as:_:)' is unavailable"),
            ]
        )
        let data = Fixture.document(arms: [Fixture.arm("R00"), head], headBroken: "Package.swift does not build")
        return Fixture.output(data)
    }

    static var builds: CommandOutput {
        Fixture.output(Fixture.document(arms: [Fixture.arm("R00"), Fixture.arm("R11")], timing: Fixture.timing))
    }

    @Test("A tuning draw builds each screened pull request with the exact revid arguments and records it")
    func tuningBuild() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let revid = BuildDrawFixture.revid(Self.builds, Self.headBroken)
        let document = try fixture.recorder(revid: revid).build(BuildRequest(name: "d1"))

        let clone = fixture.clones.appendingPathComponent("4242", isDirectory: true).path
        #expect(revid.invocations.count == 4)
        #expect(revid.invocations[0] == [fixture.binary, "--version"])
        #expect(revid.invocations[1] == [fixture.binary, "rules"])
        #expect(revid.invocations[2] == [
            fixture.binary, "pr", "--package-path", clone, "--base", BuildDrawFixture.sha(4),
            "--head", BuildDrawFixture.sha(1), "--tier", "0", "--format", "json", "--resolution-cutoff", "2026-06-01",
            "--config", fixture.store.revidConfigURL.path,
        ])
        #expect(document.prs.map(\.status) == [.builds, .headBroken, .notRun])
        #expect(document.prs[2].detail == "screen status missing-commit")
        #expect(document.prs[1].causeHead == .compilerOrLanguage)
        #expect(document.toolchainLine == BuildDrawFixture.toolchain)
        #expect(document.revidVersion == "0.1.0-dev")
        #expect(try fixture.build() == document)

        let rows = try fixture.sheetLines()
        let status = try #require(RunSheet.columns.firstIndex(of: "build_status"))
        #expect(rows.dropFirst().map { $0[status] } == ["builds", "head-broken", "not-run"])
        #expect(rows[2][status + 2] == "compiler-or-language")

        let timing = try #require(try fixture.store.readBuildTiming("d1"))
        #expect(timing.machine == MachineInfo(model: "Mac15,9", cpuCount: 16, osBuild: "25D125"))
        #expect(timing.batches == [BuildBatch(number: 1, loadBefore: [1, 2, 3], loadAfter: [1.5, 2.5, 3.5])])
        #expect(timing.prs.map(\.id) == ["owner/repo#1", "owner/repo#2"])
        #expect(timing.prs[0].timing?["head_build_test_seconds"]?.number == 30.125)
        #expect(timing.prs[1].timing == nil)
        let timingText = try String(contentsOf: fixture.store.drawFile("d1", "build-timing.json"), encoding: .utf8)
        #expect(timingText.contains("\"total_seconds\" : 61.75"))
        #expect(try fixture.store.readLedger().draws[0].opened == false)

        let before = try fixture.store.read(fixture.store.drawFile("d1", "build.json"))
        let again = BuildDrawFixture.revid()
        try fixture.recorder(revid: again, machine: FakeCommandRunner([])).build(BuildRequest(name: "d1"))
        #expect(again.invocations.count == 2)
        #expect(try fixture.store.read(fixture.store.drawFile("d1", "build.json")) == before)
    }

    @Test("An interrupted build keeps what it recorded and resumes with the pull requests not built yet")
    func resume() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let first = BuildDrawFixture.revid(Self.builds)
        #expect(throws: CorpusError.self) { try fixture.recorder(revid: first).build(BuildRequest(name: "d1")) }
        #expect(try fixture.build()?.prs.map(\.status) == [.builds, .notRun, .notRun])

        let second = BuildDrawFixture.revid(Self.headBroken)
        let document = try fixture.recorder(revid: second, machine: BuildDrawFixture.machineRunner(firstBatch: false))
            .build(BuildRequest(name: "d1"))
        #expect(second.invocations.count == 3)
        #expect(second.invocations[2].contains(BuildDrawFixture.sha(2)))
        #expect(document.prs.map(\.status) == [.builds, .headBroken, .notRun])
        let timing = try #require(try fixture.store.readBuildTiming("d1"))
        #expect(timing.batches.map(\.number) == [1, 2])
        #expect(timing.batches[0].loadAfter == nil)
        #expect(timing.prs.map(\.batch) == [1, 2])
    }

    @Test("A later batch under another toolchain line or revid version is refused before any build")
    func toolchainMismatch() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let first = BuildDrawFixture.revid(Self.builds)
        try fixture.recorder(revid: first).build(BuildRequest(name: "d1", only: ["owner/repo#1"]))

        var other = BuildDrawFixture.identity
        other.toolchainLine = "Apple Swift version 6.3 (swiftlang-6.3.0.1)"
        let second = BuildDrawFixture.revid(Self.builds)
        #expect(throws: CorpusError.self) {
            try fixture.recorder(revid: second, identity: other).build(BuildRequest(name: "d1"))
        }
        #expect(second.invocations.allSatisfy { !$0.contains("pr") })

        let newer = CommandOutput(exitStatus: 0, stdout: Data("0.2.0\n".utf8), stderr: "")
        let third = FakeCommandRunner([newer, BuildDrawFixture.rules, Self.builds])
        #expect(throws: CorpusError.self) { try fixture.recorder(revid: third).build(BuildRequest(name: "d1")) }
        #expect(third.invocations.count == 2)
        #expect(try fixture.build()?.prs.map(\.status) == [.builds, .notRun, .notRun])
    }

    @Test("§13.3: an evaluation draw is refused without --open and with uncommitted or untracked files")
    func evaluationRefusals() throws {
        let fixture = try BuildDrawFixture(split: .evaluation)
        defer { fixture.remove() }
        let unopened = BuildDrawFixture.revid(Self.builds, Self.builds)
        #expect(throws: CorpusError.refusal(
            "d1 is an evaluation draw: building it opens it, so pass --open once its pull-request list and key sheet "
                + "are committed"
        )) {
            try fixture.recorder(revid: unopened).build(BuildRequest(name: "d1"))
        }
        #expect(unopened.invocations.isEmpty)

        let untracked = BuildDrawFixture.revid(Self.builds, Self.builds)
        #expect(throws: CorpusError.self) {
            try fixture.recorder(revid: untracked).build(BuildRequest(name: "d1", open: true))
        }
        #expect(untracked.invocations.isEmpty)

        try fixture.repository.commit("draw d1")
        try fixture.store.write(Data("# edited\n".utf8), to: fixture.store.drawFile("d1", "notes.txt"))
        let dirty = BuildDrawFixture.revid(Self.builds, Self.builds)
        #expect(throws: CorpusError.self) {
            try fixture.recorder(revid: dirty).build(BuildRequest(name: "d1", open: true))
        }
        #expect(dirty.invocations.isEmpty)
        #expect(try fixture.store.readLedger().draws[0].opened == false)
    }

    @Test("§13.3: --open on a committed evaluation draw records it opened, resumes, and never rebuilds")
    func evaluationOpen() throws {
        let fixture = try BuildDrawFixture(split: .evaluation)
        defer { fixture.remove() }
        try fixture.repository.commit("draw d1")
        let first = BuildDrawFixture.revid(Self.builds)
        #expect(throws: CorpusError.self) {
            try fixture.recorder(revid: first).build(BuildRequest(name: "d1", open: true))
        }
        let entry = try fixture.store.readLedger().draws[0]
        #expect(entry.opened)
        #expect(entry.openedRevidCommit == BuildDrawFixture.identity.revidCommit)

        // build.json and build-timing.json are untracked and sheet.tsv modified: the resume still runs.
        let second = BuildDrawFixture.revid(Self.headBroken)
        let document = try fixture.recorder(revid: second, machine: BuildDrawFixture.machineRunner(firstBatch: false))
            .build(BuildRequest(name: "d1", open: true))
        #expect(document.prs.map(\.status) == [.builds, .headBroken, .notRun])

        let rebuild = BuildDrawFixture.revid(Self.builds)
        #expect(throws: CorpusError.refusal("an evaluation draw never rebuilds a built pull request: owner/repo#1")) {
            try fixture.recorder(revid: rebuild).build(BuildRequest(name: "d1", open: true, only: ["owner/repo#1"]))
        }
        #expect(rebuild.invocations.count == 2)

        var screen = try #require(try fixture.store.readScreen("d1"))
        screen.prs[2].detail = "edited after the commit"
        try fixture.store.writeScreen(screen)
        let edited = BuildDrawFixture.revid()
        #expect(throws: CorpusError.self) {
            try fixture.recorder(revid: edited).build(BuildRequest(name: "d1", open: true))
        }
        #expect(edited.invocations.isEmpty)
    }

    @Test("A tuning draw rebuilds what --only names; unknown or unscreened names are refused")
    func tuningOnly() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        try fixture.recorder(revid: BuildDrawFixture.revid(Self.builds, Self.builds))
            .build(BuildRequest(name: "d1"))
        let again = BuildDrawFixture.revid(Self.headBroken)
        let document = try fixture.recorder(revid: again, machine: BuildDrawFixture.machineRunner(firstBatch: false))
            .build(BuildRequest(name: "d1", only: ["owner/repo#1"]))
        #expect(document.prs.map(\.status) == [.headBroken, .builds, .notRun])
        for name in ["owner/repo#9", "owner/repo#3"] {
            #expect(throws: CorpusError.self) {
                try fixture.recorder(revid: BuildDrawFixture.revid())
                    .build(BuildRequest(name: "d1", only: [name]))
            }
        }
    }

    @Test("The build's sheet regeneration keeps the key columns the labellers wrote")
    func keysKept() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        var rows = try fixture.sheetLines()
        rows[1][rows[1].count - 4] = "feature"
        rows[1][rows[1].count - 1] = "checked by hand"
        let text = rows.map { $0.joined(separator: "\t") }.joined(separator: "\n") + "\n"
        try fixture.store.write(Data(text.utf8), to: fixture.store.drawFile("d1", "sheet.tsv"))
        try fixture.recorder(revid: BuildDrawFixture.revid(Self.builds, Self.builds))
            .build(BuildRequest(name: "d1"))
        let after = try fixture.sheetLines()
        #expect(Array(after[1].suffix(4)) == ["feature", "", "", "checked by hand"])
        #expect(after[1][try #require(RunSheet.columns.firstIndex(of: "build_status"))] == "builds")
        #expect(Array(after[2].suffix(4)) == ["", "", "", ""])
    }

    @Test("Key columns read back by pull request, with CRLF line ends and short rows")
    func keysFromTSV() throws {
        let header = RunSheet.columns.joined(separator: "\t")
        let filled = (["owner/repo#1"] + Array(repeating: "", count: 13) + ["bugfix", "refactor", "bugfix", "n"])
            .joined(separator: "\t")
        let text = header + "\r\n" + filled + "\r\nowner/repo#2\tx\r\n"
        #expect(try RunSheet.keys(fromTSV: text) == ["owner/repo#1": ["bugfix", "refactor", "bugfix", "n"]])
        #expect(throws: CorpusError.self) { try RunSheet.keys(fromTSV: "no header\n") }
        #expect(try RunSheet.keys(fromTSV: "").isEmpty)
    }
}
