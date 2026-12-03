import ArgumentParser
import Foundation
import RevidCorpus

/// `corpus fetch` (network, E107): a full clone of every drawn repository under
/// `<clones>/<database_id>` (or a fetch when present), each drawn pull request's
/// `refs/pull/<N>/head`, missing commits by name and the submodule commits the landed pair needs.
/// Failures are reported, never fatal; the clones are never committed.
struct FetchCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "fetch",
        abstract: "Clone or update the drawn repositories and fetch the drawn pull requests' commits (network)."
    )

    @OptionGroup var options: CorpusOptions

    @Option(name: .long, help: "The draw to fetch.")
    var draw: String

    @Option(name: .long, help: "Where the clones live (outside any git work tree).")
    var clones: String

    func run() throws {
        try CommandSupport.reporting {
            let store = try options.store()
            let report = try CorpusOperations.fetchDraw(
                draw, clones: try CommandSupport.directory(clones, option: "--clones"), store: store
            )
            CommandSupport.print(CommandSummary.fetch(report))
        }
    }
}
