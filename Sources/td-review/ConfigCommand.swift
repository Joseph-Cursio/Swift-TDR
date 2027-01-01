import ArgumentParser
import Foundation
import TDReviewCore
import TDReviewSwiftProfile

/// `td-review config`: the configuration `td-review pr` would run with (CF-1). `--explain` adds where
/// each value came from: the command line, `.td-review.yml` at the base commit, or the profile's
/// default (CF-3, E58). Reads committed trees only, and never builds or runs anything. A file
/// TD-Review cannot use exits 2 with the line at fault (RP-8).
struct ConfigCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "config",
        abstract: "Show the configuration td-review pr would use; --explain says where each value came from."
    )

    @Flag(name: .long, help: "Show where each value came from (CF-3).")
    var explain = false

    @Option(
        name: .long,
        help: "Base revision whose .td-review.yml is read. Default: merge-base with the default branch."
    )
    var base: String?

    @Option(name: .long, help: "Head revision. Default: HEAD.")
    var head: String?

    @Option(name: .long, help: "Root of the SwiftPM package.")
    var packagePath: String = "."

    @Option(name: .long, help: ArgumentHelp(RunConfiguration.configHelp))
    var config: String?

    @Option(name: .long, help: "As td-review pr's --tier, to see what it overrides.")
    var tier: Int?

    @Option(name: .long, help: "As td-review pr's --repeat.")
    var `repeat`: Int?

    @Option(name: .long, help: "As td-review pr's --watchdog.")
    var watchdog: Double?

    func validate() throws {
        for (option, value) in [("--base", base), ("--head", head)] where value?.isEmpty == true {
            throw ValidationError("\(option) needs a revision; the value is empty")
        }
        guard tier.map({ Tier(rawValue: $0) != nil }) ?? true else {
            throw ValidationError("--tier must be 0, 1 or 2")
        }
        guard (watchdog ?? 1) > 0, (`repeat` ?? 1) >= 1 else {
            throw ValidationError("--watchdog must be positive and --repeat at least 1")
        }
    }

    func run() throws {
        let report: ConfigReport
        do {
            let repository = try GitRepository.discover(containing: packagePath)
            let prefix = ChangedPathDiff.normalisedPrefix(try repository.relativePrefix(of: packagePath))
            let selection = try RevisionSelection.resolve(in: repository, base: base, head: head)
            let (resolved, loaded) = try RunConfiguration.resolve(
                repository: repository, selection: selection, packagePrefix: prefix, explicitPath: config,
                commandLine: ResolvedConfig.CommandLine(tier: tier, repetitions: `repeat`, watchdog: watchdog)
            )
            report = resolved.report
            let warnings = loaded.warnings + KnownFlakyChangeRenderer.warnings(loaded.knownFlakyChange)
            warnings.forEach { Self.writeError("warning: \($0)") }
        } catch let error as GitError {
            throw Self.failure(error.description)
        } catch let error as InvalidRevisionError {
            throw Self.failure(error.description)
        } catch let error as MissingBaseError {
            throw Self.failure(error.description)
        } catch let error as ConfigError {
            throw Self.failure(error.description)
        }
        print(Self.text(report, explain: explain), terminator: "")
    }

    /// `key: value` per line, a list as `[a, b]`; `--explain` adds the file line and each source.
    static func text(_ report: ConfigReport, explain: Bool) -> String {
        guard !explain else {
            return report.lines.joined(separator: "\n") + "\n"
        }
        let lines = report.entries.map { entry in
            let isList = !["repeat", "tier", "watchdog"].contains(entry.key)
            return "\(entry.key): " + (isList ? "[\(entry.values.joined(separator: ", "))]" : entry.values.joined())
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func failure(_ message: String) -> ExitCode {
        writeError("error: \(message)")
        return ExitCode(ExitStatus.usageOrConfigError.rawValue)
    }

    private static func writeError(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }
}
