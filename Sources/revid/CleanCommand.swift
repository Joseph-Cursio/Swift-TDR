import ArgumentParser
import Foundation
import TDReviewCore

/// `revid clean` (NFR-7, E135): stops what killed runs left running and removes their folders, and SwiftPM's lock files
/// for them. A run whose owning revid process is still running is left alone, as is one that was kept on purpose.
struct CleanCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "clean",
        abstract: "Stop what killed runs of revid pr left running, and remove their files.",
        discussion: """
            The files are the arm workspaces, logs and homes in the temporary directory. Runs made with \
            --keep-workspaces stay, and so do those of a revid that is still running.
            """
    )

    @Flag(name: .long, help: "Only say what would be stopped and removed.")
    var dryRun = false

    @Flag(name: .long, help: "Also remove the runs made with --keep-workspaces.")
    var kept = false

    /// Where `revid pr` puts each run's scratch directory.
    static var scratchRoot: String {
        FileManager.default.temporaryDirectory.appendingPathComponent("revid-arms", isDirectory: true).path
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
