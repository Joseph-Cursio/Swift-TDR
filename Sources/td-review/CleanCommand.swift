import ArgumentParser
import Foundation
import TDReviewCore

/// `td-review clean` (NFR-7, E135): stops what killed runs left running and removes their folders, and SwiftPM's lock
/// files for them. A run whose owning TD-Review process is still running is left alone, as is one that was kept on
/// purpose.
struct CleanCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "clean",
        abstract: "Stop what killed runs of td-review pr left running, and remove their files.",
        discussion: """
            The files are the arm workspaces, logs and homes in the temporary directory. Runs made with \
            --keep-workspaces stay, and so do those of a TD-Review that is still running.
            """
    )

    @Flag(name: .long, help: "Only say what would be stopped and removed.")
    var dryRun = false

    @Flag(name: .long, help: "Also remove the runs made with --keep-workspaces.")
    var kept = false

    /// Where `td-review pr` puts each run's scratch directory.
    static var scratchRoot: String {
        FileManager.default.temporaryDirectory.appendingPathComponent("td-review-arms", isDirectory: true).path
    }

    func run() throws {
        let outcome = RunCleaner(
            root: Self.scratchRoot, temporary: FileManager.default.temporaryDirectory.path, includesKept: kept,
            isDryRun: dryRun
        )
        .clean { FileHandle.standardOutput.write(Data("\($0)\n".utf8)) }
        if outcome.hasFailed {
            throw ExitCode.failure
        }
    }
}
