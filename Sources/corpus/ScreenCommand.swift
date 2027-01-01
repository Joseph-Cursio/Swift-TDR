import ArgumentParser
import Foundation
import TDReviewCorpus

/// `corpus screen` (offline, E107): per drawn pull request, the merge method and the landed pair
/// from the clone, then the static screen (`SwiftStaticScreen`, which never runs a manifest);
/// writes `screen.json` and `sheet.tsv`. Static screens may run on any draw, opened or not.
struct ScreenCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "screen",
        abstract: "Infer each drawn pull request's landed pair and run the static screens (offline)."
    )

    @OptionGroup var options: CorpusOptions

    @Option(name: .long, help: "The draw to screen.")
    var draw: String

    @Option(name: .long, help: "Where corpus fetch put the clones.")
    var clones: String

    func run() throws {
        try CommandSupport.reporting {
            let store = try options.store()
            let screen = try CorpusOperations.screenDraw(
                draw,
                clones: try CommandSupport.directory(clones, option: "--clones"),
                store: store,
                identity: try CommandSupport.identity(toolchain: true, store: store)
            )
            CommandSupport.print(CommandSummary.screen(screen, store: store, build: try store.readBuild(draw)))
        }
    }
}
