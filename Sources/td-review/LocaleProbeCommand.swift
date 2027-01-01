import ArgumentParser
import Foundation
import TDReviewSwiftProfile

/// EX-10, E102: `td-review locale-probe <file>`, hidden: the process `td-review pr` starts once per run, under
/// the tests' environment, to read `Locale.current` for the fingerprint (``LocaleProbe``). It reads no
/// git, configuration or standard input, and prints nothing.
struct LocaleProbeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: LocaleProbe.subcommand,
        abstract: "Internal: writes Locale.current for td-review pr's fingerprint (E102).",
        shouldDisplay: false
    )

    /// E102: how `td-review pr` starts this command: its own executable, else `arguments[0]` made absolute
    /// when it names a path.
    static var launch: LocaleProbeLaunch {
        if let path = Bundle.main.executablePath {
            return .command([path, LocaleProbe.subcommand])
        }
        guard let first = CommandLine.arguments.first, first.contains("/") else {
            return .executableNotFound
        }
        let directory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        let path = URL(fileURLWithPath: first, relativeTo: directory).standardizedFileURL.path
        return .command([path, LocaleProbe.subcommand])
    }

    @Argument(help: "The file the probe writes.")
    var output: String

    func run() throws {
        try LocaleProbe.write(to: output)
    }
}
