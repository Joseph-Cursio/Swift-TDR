import ArgumentParser
import Foundation
import TDReviewCorpus

/// `corpus draw` (E107): selects m repositories of a split by seeded hash rank, fetches their
/// missing pull-request files (network, unless `--offline`), selects up to k ordinary pull requests
/// from each, and writes `draw.json`, `sheet.tsv` and the ledger entry. `--replay` recomputes a
/// committed draw offline and exits 1 when the bytes differ.
struct DrawCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "draw",
        abstract: "Draw pull requests from the frame, or replay a committed draw (--replay)."
    )

    @OptionGroup var options: CorpusOptions

    @Option(name: .long, help: "The draw's name (its directory under draws/).")
    var name: String

    @Option(name: .long, help: "The split to draw from: tuning or evaluation.")
    var split: CorpusSplit?

    @Option(name: .long, help: "Repositories to draw (m).")
    var repos: Int?

    @Option(name: .long, help: "Pull requests per repository, at most (k).")
    var perRepo: Int?

    @Option(name: .long, help: "The draw seed. Default: <frame seed>|<name>.")
    var seed: String?

    @Flag(name: .long, help: "Read only committed pull-request files; a missing one is an error.")
    var offline = false

    @Flag(name: .long, help: "Recompute the committed draw offline; exit 1 when its bytes differ.")
    var replay = false

    func validate() throws {
        guard !name.isEmpty else {
            throw ValidationError("--name needs a value; the value is empty")
        }
        if replay {
            guard split == nil, repos == nil, perRepo == nil, seed == nil, !offline else {
                throw ValidationError("--replay reads the draw's parameters from the ledger; pass only --name")
            }
            return
        }
        guard split != nil, let repos, let perRepo else {
            throw ValidationError("a draw needs --split, --repos and --per-repo")
        }
        guard repos > 0, perRepo > 0 else {
            throw ValidationError("--repos and --per-repo must be positive")
        }
        guard seed?.isEmpty != true else {
            throw ValidationError("--seed needs a value; the value is empty")
        }
    }

    func run() throws {
        try CommandSupport.reporting {
            let store = try options.store()
            if replay {
                try runReplay(store: store)
                return
            }
            guard let split, let repos, let perRepo else {
                throw CorpusError.invalidInput("a draw needs --split, --repos and --per-repo")
            }
            let request = DrawRequest(
                name: name, split: split, repos: repos, perRepo: perRepo, seed: seed,
                today: offline ? nil : CommandSupport.todayUTC()
            )
            let draw = try CorpusOperations.makeDraw(
                request,
                host: offline ? nil : GitHubCLIHost(),
                store: store,
                identity: try CommandSupport.identity(toolchain: false, store: store)
            )
            CommandSupport.print(CommandSummary.draw(draw, store: store))
        }
    }

    private func runReplay(store: CorpusStore) throws {
        let result = try CorpusOperations.replayDraw(name, store: store)
        let lines = CommandSummary.replay(result, recorded: try store.read(store.drawFile(name, "draw.json")))
        guard result.matches else {
            lines.forEach(CommandSupport.writeError)
            throw ExitCode.failure
        }
        CommandSupport.print(lines)
    }
}
