import ArgumentParser
import Foundation
import TDReviewCorpus

/// `corpus ledger` (E107): the draws in creation order, with split, m, k, pull-request count and
/// whether each was opened.
struct LedgerCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "ledger",
        abstract: "List the draws in the ledger: split, m, k, pull requests, and whether each was opened."
    )

    @OptionGroup var options: CorpusOptions

    func run() throws {
        try CommandSupport.reporting {
            let store = try options.store()
            try store.requireRoot()
            CommandSupport.print(try CommandSummary.ledger(try store.readLedger(), store: store))
        }
    }
}
