import ArgumentParser
import Foundation
import TDReviewCore
import TDReviewCorpus

/// What the subcommands share: RP-8's exit mapping (every refusal, missing input, git or host error
/// exits 2 with one `error:` line on standard error), the tool identity, and printing.
enum CommandSupport {
    /// Runs `body`; an explicit `ExitCode` passes through, any other error is written to standard
    /// error and exits 2 (``ExitStatus/usageOrConfigError``).
    static func reporting(_ body: () throws -> Void) throws {
        do {
            try body()
        } catch let exit as ExitCode {
            throw exit
        } catch {
            writeError("error: " + String(describing: error))
            throw ExitCode(ExitStatus.usageOrConfigError.rawValue)
        }
    }

    /// The identity of the TD-Review repository holding the current directory (E107), with the
    /// toolchain line when `toolchain`; tracked changes to the files the corpus commands write
    /// (`store`'s outputs) do not make it dirty, an edited `revid.yml` or `contamination.json` does.
    static func identity(toolchain: Bool, store: CorpusStore) throws -> ToolIdentity {
        try ToolIdentity.current(
            repositoryContaining: FileManager.default.currentDirectoryPath, toolchain: toolchain,
            excluding: store.outputPaths
        )
    }

    /// Today's UTC day: the one clock read the corpus tool makes, at the command boundary, so a frame
    /// or a fetching draw refuses a window that has not closed yet (the logic never reads the clock).
    static func todayUTC() -> CorpusDay {
        CorpusDay(daysSinceEpoch: Int((Date().timeIntervalSince1970 / 86_400).rounded(.down)))
    }

    /// An absolute directory URL for a path given on the command line.
    static func directory(_ path: String, option: String) throws -> URL {
        guard !path.isEmpty else {
            throw CorpusError.invalidInput("\(option) needs a directory; the value is empty")
        }
        let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        return URL(fileURLWithPath: path, isDirectory: true, relativeTo: base).absoluteURL.standardizedFileURL
    }

    /// Prints `lines` to standard output.
    static func print(_ lines: [String]) {
        Swift.print(lines.joined(separator: "\n"))
    }

    /// Writes one line to standard error.
    static func writeError(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }
}
