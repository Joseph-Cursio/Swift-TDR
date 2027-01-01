import ArgumentParser
import Foundation
import TDReviewCorpus

/// `corpus build` (E107): `td-review pr --tier 0` on each screened pull request's landed pair, one at
/// a time, recording buildability by cause in `build.json`, measurements in `build-timing.json`,
/// and `sheet.tsv`, after each pull request (resumable). Runs third-party manifests, plugins and
/// macros as the current user: run it in a VM without credentials (docs/corpus/README.md, Safety). An
/// evaluation draw is built only with `--open`, from a committed draw directory, and is then opened.
struct BuildCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "build",
        abstract: "Build each screened pull request's landed pair with td-review pr --tier 0 (runs third-party code)."
    )

    @OptionGroup var options: CorpusOptions

    @Option(name: .long, help: "The draw to build.")
    var draw: String

    @Option(name: .long, help: "Where corpus fetch put the clones.")
    var clones: String

    @Option(name: .long, help: "The TD-Review binary to run (e.g. .build/release/td-review).")
    var tdReview: String

    @Flag(name: .long, help: "Open an evaluation draw: required to build one; recorded in the ledger.")
    var open = false

    @Option(name: .long, help: "Only these pull requests, comma-separated (owner/name#N).")
    var only: String?

    func validate() throws {
        guard !tdReview.isEmpty else {
            throw ValidationError("--td-review needs a path; the value is empty")
        }
        guard only.map({ !Self.ids($0).isEmpty }) ?? true else {
            throw ValidationError("--only needs at least one pull request (owner/name#N)")
        }
    }

    func run() throws {
        try CommandSupport.reporting {
            let store = try options.store()
            let request = BuildRequest(name: draw, open: open, only: only.map(Self.ids))
            let build = try CorpusOperations.buildDraw(
                request,
                clones: try CommandSupport.directory(clones, option: "--clones"),
                store: store,
                identity: try CommandSupport.identity(toolchain: true, store: store),
                tdReview: TDReviewRunner(binary: tdReview)
            )
            CommandSupport.print(CommandSummary.build(build, store: store, screen: try store.readScreen(draw)))
        }
    }

    /// The pull-request ids of a comma-separated list, trimmed, empty items dropped.
    static func ids(_ list: String) -> [String] {
        list.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
