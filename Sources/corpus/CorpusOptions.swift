import ArgumentParser
import Foundation
import TDReviewCorpus

/// `--corpus`, shared by every subcommand (E107).
struct CorpusOptions: ParsableArguments {
    @Option(
        name: .long,
        help: "The corpus directory. Default: docs/corpus of the git repository holding the current directory."
    )
    var corpus: String?

    /// The corpus store `--corpus` names.
    func store() throws -> CorpusStore {
        CorpusStore(
            root: try CorpusLocation.resolve(
                explicit: corpus, currentDirectory: FileManager.default.currentDirectoryPath
            )
        )
    }
}
