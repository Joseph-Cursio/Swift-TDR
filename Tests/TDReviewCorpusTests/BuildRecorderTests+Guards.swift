import Foundation
@testable import TDReviewCorpus
import Testing

/// The checks a build makes before TD-Review runs (the binary's rule table, the sheet, the clones `--only`
/// names, an evaluation draw's clean checkout, the configuration's pin) and the landed pair each entry
/// records.
extension BuildRecorderTests {
    static var infra: CommandOutput {
        let arms = [TDReviewReportFixtures.arm("R00"), TDReviewReportFixtures.arm("R11")]
        return TDReviewReportFixtures.output(TDReviewReportFixtures.document(arms: arms), exit: 3)
    }

    @Test("A binary whose td-review rules differs from the checkout's is refused before the ledger or td-review pr")
    func ruleTableMismatch() throws {
        let fixture = try BuildDrawFixture(split: .evaluation)
        defer { fixture.remove() }
        try fixture.repository.commit("draw d1")
        let stale = CommandOutput(exitStatus: 0, stdout: Data("# Rules\n\nan older table\n".utf8), stderr: "")
        let tdReview = FakeCommandRunner([BuildDrawFixture.version, stale, Self.builds])
        #expect {
            try fixture.recorder(tdReview: tdReview).build(BuildRequest(name: "d1", open: true))
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("rule table differs from this checkout's")
        }
        #expect(tdReview.invocations.allSatisfy { !$0.contains("pr") })
        #expect(try fixture.store.readLedger().draws[0].opened == false)
        #expect(try fixture.build() == nil)
    }

    @Test("An evaluation draw is refused from a dirty checkout, before anything is written")
    func evaluationDirtyCheckout() throws {
        let fixture = try BuildDrawFixture(split: .evaluation)
        defer { fixture.remove() }
        try fixture.repository.commit("draw d1")
        var dirty = BuildDrawFixture.identity
        dirty.revidDirty = true
        let tdReview = BuildDrawFixture.tdReview(Self.builds, Self.builds)
        #expect(throws: CorpusError.self) {
            try fixture.recorder(tdReview: tdReview, identity: dirty).build(BuildRequest(name: "d1", open: true))
        }
        #expect(tdReview.invocations.isEmpty)
        #expect(try fixture.store.readLedger().draws[0].opened == false)
    }

    @Test("Opening an evaluation draw keeps a ledger entry another draw appended while the build checked")
    func openingKeepsConcurrentDraw() throws {
        let fixture = try BuildDrawFixture(split: .evaluation)
        defer { fixture.remove() }
        try fixture.repository.commit("draw d1")
        let tdReview = BuildDrawFixture.tdReview(Self.builds, Self.builds)
        tdReview.onRun = { arguments in
            guard arguments.last == "rules" else {
                return
            }
            let ledger = try fixture.store.readLedger()
            var other = ledger.draws[0]
            other.name = "d2"
            try fixture.store.writeLedger(try ledger.appending(other))
        }
        try fixture.recorder(tdReview: tdReview).build(BuildRequest(name: "d1", open: true))
        let ledger = try fixture.store.readLedger()
        #expect(ledger.draws.map(\.name) == ["d1", "d2"])
        #expect(ledger.draws[0].opened && !ledger.draws[1].opened)
    }

    @Test("A sheet that does not read is refused before the first td-review pr, the record or the opening")
    func unreadableSheetBeforeBuild() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let sheet = fixture.store.drawFile("d1", "sheet.tsv")
        let latin1 = try #require(try String(contentsOf: sheet, encoding: .utf8)
            .replacingOccurrences(of: "\t\t\t\n", with: "\t\tcaf\u{E9}\t\n")
            .data(using: .isoLatin1))
        try fixture.store.write(latin1, to: sheet)
        let tdReview = BuildDrawFixture.tdReview(Self.builds, Self.builds)
        #expect(throws: CorpusError.self) { try fixture.recorder(tdReview: tdReview).build(BuildRequest(name: "d1")) }
        #expect(tdReview.invocations.allSatisfy { !$0.contains("pr") })
        #expect(try fixture.build() == nil)
        #expect(try fixture.store.read(sheet) == latin1)
    }

    @Test("--only naming a pull request with no clone is refused up front; a recorded infra entry stays")
    func onlyWithoutClone() throws {
        let fixture = try BuildDrawFixture(split: .evaluation)
        defer { fixture.remove() }
        try fixture.repository.commit("draw d1")
        try fixture.recorder(tdReview: BuildDrawFixture.tdReview(Self.infra, Self.builds))
            .build(BuildRequest(name: "d1", open: true))
        #expect(try fixture.build()?.prs.map(\.status) == [.infra, .builds, .notRun])
        let recorded = try fixture.store.read(fixture.store.drawFile("d1", "build.json"))

        let clone = fixture.clones.appendingPathComponent(String(ScreenFixtures.databaseId), isDirectory: true)
        try FileManager.default.removeItem(at: clone)
        let retry = BuildDrawFixture.tdReview(Self.builds)
        #expect {
            try fixture.recorder(tdReview: retry, machine: FakeCommandRunner([]))
                .build(BuildRequest(name: "d1", open: true, only: ["owner/repo#1"]))
        } throws: { error in
            guard case CorpusError.missingInput(let message) = error else {
                return false
            }
            return message.contains("no clone or landed pair") && message.contains("owner/repo#1")
        }
        #expect(retry.invocations.allSatisfy { !$0.contains("pr") })
        #expect(try fixture.store.read(fixture.store.drawFile("d1", "build.json")) == recorded)

        try FileManager.default.createDirectory(at: clone, withIntermediateDirectories: true)
        let resume = BuildDrawFixture.tdReview()
        let document = try fixture.recorder(tdReview: resume, machine: FakeCommandRunner([]))
            .build(BuildRequest(name: "d1", open: true))
        #expect(document.prs.map(\.status) == [.infra, .builds, .notRun])
    }

    @Test("A later batch under an edited revid.yml is refused; build.json records the configuration's digest")
    func configurationPin() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let document = try fixture.recorder(tdReview: BuildDrawFixture.tdReview(Self.builds))
            .build(BuildRequest(name: "d1", only: ["owner/repo#1"]))
        #expect(document.revidConfigSha256.count == 64)
        try fixture.store.write(Data("watchdog: 30\n".utf8), to: fixture.store.tdReviewConfigURL)
        let second = BuildDrawFixture.tdReview(Self.builds)
        #expect {
            try fixture.recorder(tdReview: second).build(BuildRequest(name: "d1"))
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("one draw is built under one configuration")
        }
        #expect(second.invocations.allSatisfy { !$0.contains("pr") })
    }

    @Test("Entries record their landed pair; a re-screen moving it reads stale-pair, and a tuning draw rebuilds it")
    func stalePairTuning() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let built = try fixture.recorder(tdReview: BuildDrawFixture.tdReview(Self.builds, Self.headBroken))
            .build(BuildRequest(name: "d1"))
        #expect(built.prs[0].landedBase == BuildDrawFixture.sha(4))
        #expect(built.prs[0].landedHead == BuildDrawFixture.sha(1))
        #expect(built.prs[2].landedBase == nil)

        var screen = try #require(try fixture.store.readScreen("d1"))
        screen.prs[0].mergeMethod = .rebase
        screen.prs[0].landedBase = BuildDrawFixture.sha(7)
        try fixture.store.writeScreen(screen)
        try CorpusOperations.regenerateSheet("d1", store: fixture.store)
        let status = try #require(RunSheet.columns.firstIndex(of: "build_status"))
        let rows = try fixture.sheetLines()
        #expect(rows[1][status] == "stale-pair")
        #expect(rows[1][status + 1].isEmpty && rows[1][status + 2].isEmpty)
        #expect(rows[2][status] == "head-broken")
        let stale = CommandSummary.build(built, store: fixture.store, screen: screen)
        #expect(stale.first?.hasPrefix("stale-pair: owner/repo#1 was built on 444444444444..111111111111") == true)

        let rebuild = BuildDrawFixture.tdReview(Self.headBroken)
        let machine = BuildDrawFixture.machineRunner(firstBatch: false)
        let document = try fixture.recorder(tdReview: rebuild, machine: machine)
            .build(BuildRequest(name: "d1"))
        #expect(rebuild.invocations.count == 3)
        #expect(rebuild.invocations[2].contains(BuildDrawFixture.sha(7)))
        #expect(document.prs.map(\.status) == [.headBroken, .headBroken, .notRun])
        #expect(document.prs[0].landedBase == BuildDrawFixture.sha(7))
        #expect(try fixture.sheetLines()[1][status] == "head-broken")
        let summary = CommandSummary.build(document, store: fixture.store, screen: screen)
        #expect(summary.first?.hasPrefix("build d1") == true)
    }

    @Test("A re-screen of a pull request that was not fetched keeps its build result")
    func notFetchedKeepsResult() throws {
        let fixture = try BuildDrawFixture(split: .tuning)
        defer { fixture.remove() }
        let first = fixture.recorder(tdReview: BuildDrawFixture.tdReview(Self.builds))
        _ = try first.build(BuildRequest(name: "d1", only: ["owner/repo#1"]))
        let recorded = try #require(try fixture.build()?.prs.first)
        #expect(recorded.status == .builds)
        var screen = try #require(try fixture.store.readScreen("d1"))
        screen.prs[0] = ScreenEntry(id: "owner/repo#1", status: .notFetched, detail: "no clone")
        try fixture.store.writeScreen(screen)
        try CorpusOperations.regenerateSheet("d1", store: fixture.store)
        let lines = try fixture.sheetLines()
        #expect(!lines.joined().contains("stale-pair"))

        let second = fixture.recorder(
            tdReview: BuildDrawFixture.tdReview(Self.builds), machine: BuildDrawFixture.machineRunner(firstBatch: false)
        )
        _ = try second.build(BuildRequest(name: "d1", only: ["owner/repo#2"]))
        #expect(try fixture.build()?.prs.first == recorded)
    }

    @Test("An evaluation draw never rebuilds a stale-pair entry: it keeps the recorded pair and reports it")
    func stalePairEvaluation() throws {
        let fixture = try BuildDrawFixture(split: .evaluation)
        defer { fixture.remove() }
        try fixture.repository.commit("draw d1")
        try fixture.recorder(tdReview: BuildDrawFixture.tdReview(Self.builds, Self.builds))
            .build(BuildRequest(name: "d1", open: true))
        var screen = try #require(try fixture.store.readScreen("d1"))
        screen.prs[0].landedBase = BuildDrawFixture.sha(7)
        try fixture.store.writeScreen(screen)
        try fixture.repository.commit("re-screen d1")
        let resume = BuildDrawFixture.tdReview()
        let document = try fixture.recorder(tdReview: resume, machine: FakeCommandRunner([]))
            .build(BuildRequest(name: "d1", open: true))
        #expect(resume.invocations.allSatisfy { !$0.contains("pr") })
        #expect(document.prs[0].status == .builds)
        #expect(document.prs[0].landedBase == BuildDrawFixture.sha(4))
        let status = try #require(RunSheet.columns.firstIndex(of: "build_status"))
        #expect(try fixture.sheetLines()[1][status] == "stale-pair")
        #expect(CommandSummary.screen(screen, store: fixture.store, build: document).first?
            .hasPrefix("stale-pair: owner/repo#1") == true)
    }
}
