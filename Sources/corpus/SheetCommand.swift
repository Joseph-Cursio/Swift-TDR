import ArgumentParser
import Foundation
import TDReviewCorpus

/// `corpus sheet` (E107): rewrites a draw's `sheet.tsv` from its `draw.json`, `screen.json` and
/// `build.json`, keeping the key columns the existing sheet holds.
struct SheetCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sheet",
        abstract: "Regenerate a draw's run sheet (sheet.tsv), keeping its key columns."
    )

    @OptionGroup var options: CorpusOptions

    @Option(name: .long, help: "The draw whose sheet to regenerate.")
    var draw: String

    func run() throws {
        try CommandSupport.reporting {
            let store = try options.store()
            let rows = try CorpusOperations.regenerateSheet(draw, store: store)
            CommandSupport.print(CommandSummary.sheet(draw, rows: rows.count, store: store))
        }
    }
}
