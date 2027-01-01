import Foundation
import TDReviewCore
@testable import TDReviewCorpus

/// A corpus inside a throwaway git repository with one screened draw of three pull requests (two
/// screened, one `missing-commit`), the clone directory TD-Review would be pointed at, and fake TD-Review and
/// machine runners for ``BuildRecorder``.
struct BuildDrawFixture {
    static let toolchain = "Apple Swift version 6.4 (swiftlang-6.4.0.34.1)"
    static let version = CommandOutput(exitStatus: 0, stdout: Data("0.1.0-dev\n".utf8), stderr: "")
    /// `td-review rules` as a binary built from this checkout prints it.
    static let rules = CommandOutput(
        exitStatus: 0, stdout: Data(((try? TDReviewRunner.expectedRules()) ?? "").utf8), stderr: ""
    )

    /// A fake TD-Review answering `--version`, `rules` (this checkout's), then `outputs` for each `td-review pr`.
    static func tdReview(_ outputs: CommandOutput...) -> FakeCommandRunner {
        FakeCommandRunner([version, rules] + outputs)
    }

    let repository: CorpusGitFixture
    let store: CorpusStore
    let clones: URL
    let draw: DrawDocument
    /// A stand-in TD-Review binary (a file the recorder hashes; the fake runner answers for it).
    let binary: String

    static var identity: ToolIdentity {
        var value = CorpusFixtures.identity
        value.toolchainLine = toolchain
        return value
    }

    static func sha(_ digit: Int) -> String {
        String(repeating: String(digit), count: 40)
    }

    init(split: CorpusSplit) throws {
        repository = try CorpusGitFixture()
        store = CorpusStore(root: repository.root.appendingPathComponent("corpus", isDirectory: true))
        clones = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-corpus-build-clones-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: clones.appendingPathComponent(String(ScreenFixtures.databaseId)), withIntermediateDirectories: true
        )
        binary = clones.appendingPathComponent("td-review").path
        try Data("TD-Review binary 1\n".utf8).write(to: URL(fileURLWithPath: binary))
        var document = ScreenFixtures.draw("d1", prs: (1...3).map { ScreenFixtures.drawn($0, merge: Self.sha($0)) })
        document.split = split
        draw = document
        try store.writeJSON(ContaminationList(repositories: []), to: store.contaminationURL)
        try store.write(Data("# no keys\n".utf8), to: store.tdReviewConfigURL)
        try store.writeDraw(draw)
        let entry = LedgerEntry(
            name: "d1", split: split, seed: "seed", repos: 1, perRepo: 3, asOf: CorpusFixtures.asOf,
            frameSha256: draw.frameSha256, revidCommit: Self.sha(9), revidDirty: false, ruleTable: "0123456789ab",
            opened: false
        )
        try store.writeLedger(Ledger(draws: [entry]))
        let screened = (1...2).map { number in
            ScreenEntry(
                id: "owner/repo#\(number)", status: .screened, mergeMethod: .merge,
                landedBase: Self.sha(number + 3), landedHead: Self.sha(number),
                screen: ScreenFields(StaticScreenFixture.result())
            )
        }
        let missing = ScreenEntry(id: "owner/repo#3", status: .missingCommit, detail: "no merge commit")
        try store.writeScreen(ScreenDocument(name: "d1", identity: Self.identity, prs: screened + [missing]))
        try CorpusOperations.regenerateSheet("d1", store: store)
    }

    func remove() {
        try? FileManager.default.removeItem(at: repository.root)
        try? FileManager.default.removeItem(at: clones)
    }

    /// Fake machine readings: model, CPU count, macOS build, then the load before and after.
    static func machineRunner(firstBatch: Bool = true) -> FakeCommandRunner {
        let text = { (value: String) in CommandOutput(exitStatus: 0, stdout: Data(value.utf8), stderr: "") }
        let machine = firstBatch ? [text("Mac15,9\n"), text("16\n"), text("25D125\n")] : []
        return FakeCommandRunner(machine + [text("{ 1.00 2.00 3.00 }\n"), text("{ 1.50 2.50 3.50 }\n")])
    }

    /// A recorder on fake runners: `td-review` answers `--version` first, then `rules`, then each `td-review pr`.
    func recorder(
        tdReview: FakeCommandRunner,
        machine: FakeCommandRunner = machineRunner(),
        identity: ToolIdentity = identity
    ) -> BuildRecorder {
        BuildRecorder(
            store: store,
            identity: identity,
            tdReview: TDReviewRunner(binary: binary, runner: tdReview, clock: RunClock { 0 }),
            clones: clones,
            machine: MachineReader(runner: machine),
            git: CorpusGitFixture.corpusGit
        )
    }

    func build() throws -> BuildDocument? {
        try store.readBuild("d1")
    }

    func sheetLines() throws -> [[String]] {
        let text = try String(contentsOf: store.drawFile("d1", "sheet.tsv"), encoding: .utf8)
        return text.split(separator: "\n").map { $0.components(separatedBy: "\t") }
    }
}
