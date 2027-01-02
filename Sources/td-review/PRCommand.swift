import ArgumentParser
import Foundation
import TDReviewCore
import TDReviewSwiftProfile

/// `td-review pr`: the behavior matrix for one package between two commits (EX-1, RP-1–RP-5).
///
/// Each arm is built and run in a scratch workspace written from the commit, never in the
/// checkout (NFR-4), and removed afterwards (NFR-7).
/// Exit codes (RP-8): 0 when the report was written, whatever it found; 2 for usage, git and
/// configuration errors; 3 when an arm could not run (INFRA).
/// Before the first build it warns, on standard error, that both commits' code runs with the
/// user's privileges (NFR-9). Then it says there when a step begins, unless `--quiet` (E156).
struct PRCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "pr",
        abstract: "Build and run the tests at both commits and show how each test's outcome moved.",
        discussion: "Both commits' code runs on this machine without a sandbox, with your access to files and the "
            + "network (NFR-9). Run it only on code you would run yourself."
    )

    enum Format: String, ExpressibleByArgument, CaseIterable {
        case text, json, markdown
    }

    @Option(name: .long, help: "Base revision. Default: merge-base of the head and the default branch (IN-1).")
    var base: String?

    @Option(name: .long, help: "Head revision. Default: HEAD, which needs a working tree without uncommitted changes.")
    var head: String?

    @Option(name: .long, help: "Root of the SwiftPM package.")
    var packagePath: String = "."

    @Option(
        name: .long,
        help: ArgumentHelp(
            "Arms to run: 0 = R00 + R11; 1 adds R01 (new tests on old code); 2 adds R10 (old tests on new code). "
                + "Default: .td-review.yml's tier, else 2."
        )
    )
    var tier: Int?

    @Option(
        name: .long,
        help: "Seconds a test run may print nothing before it is stopped (SW-20). Default: .td-review.yml's, else 120."
    )
    var watchdog: Double?

    @Option(
        name: .long,
        help: "Runs of each cell that flips, the first included (EX-5). Default: .td-review.yml's, or 3."
    )
    var `repeat`: Int?

    @Option(name: .long, help: ArgumentHelp(RunConfiguration.configHelp))
    var config: String?

    @Option(name: .long, help: "Runs of each repeated hybrid cell (EX-5). Default: --repeat.")
    var repeatHybrid: Int?

    @Option(name: .long, help: "Compile-repair rounds per test target before it reads DNC(target) (EX-4).")
    var repairRounds: Int = 5

    @Flag(name: .long, help: "Run the hybrid arms on the whole test tree, not only the rows meaningful in them (EX-2).")
    var hybridFull = false

    @Option(
        name: .long,
        help: ArgumentHelp(
            "Support scope (CL-2): target marks every test of a target whose support changed; callgraph marks only "
                + "the tests whose context reaches the changed helper (SW-14), labelled narrowed."
        )
    )
    var supportScope: SupportScope = .target

    /// EX-10, SW-9: the corpus passes the PR's merge date; a live PR takes the run date.
    @Option(
        name: .long,
        help: ArgumentHelp(
            "YYYY-MM-DD: a revision with no committed Package.resolved resolves each dependency to the newest "
                + "version tagged by the end of this day, UTC (EX-10). Default: the run date."
        )
    )
    var resolutionCutoff: String?

    /// NFR-13: for a package that needs a variable ``SwiftBuildEnvironment`` does not pass.
    @Option(
        name: .long, parsing: .singleValue,
        help: ArgumentHelp(
            "Pass this variable of your environment to builds and tests; repeatable. All code of both commits can read "
                + "it. In the report a value of 8 or more characters reads <NAME> (NFR-13).", valueName: "name"
        )
    )
    var passEnv: [String] = []

    @Option(name: .long, help: "Output format: \(Format.allCases.map(\.rawValue).joined(separator: ", ")).")
    var format: Format = .text

    @Flag(
        name: .long,
        help: "Text only: list every row, uncapped (JSON always lists every row; the Markdown comment stays capped)."
    )
    var all = false

    @Flag(
        name: .long,
        help: "Text only: print all of the provenance and timing (the JSON and the Markdown comment always have it)."
    )
    var provenance = false

    @Flag(name: .long, help: "Don't say on standard error which step the run is at. Warnings and errors still show.")
    var quiet = false

    @Flag(name: .long, help: "Keep the arms' workspaces, logs and homes for inspection.")
    var keepWorkspaces = false

    func validate() throws {
        for (option, value) in [("--base", base), ("--head", head)] where value?.isEmpty == true {
            throw ValidationError("\(option) needs a revision; the value is empty")
        }
        guard tier.map({ Tier(rawValue: $0) != nil }) ?? true else {
            throw ValidationError("--tier must be 0, 1 or 2")
        }
        guard (watchdog ?? 1) > 0 else {
            throw ValidationError("--watchdog must be positive")
        }
        guard (`repeat` ?? 1) >= 1, (repeatHybrid ?? 1) >= 1 else {
            throw ValidationError("--repeat and --repeat-hybrid must be at least 1")
        }
        guard repairRounds >= 1 else {
            throw ValidationError("--repair-rounds must be at least 1")
        }
        if let problem = SwiftBuildEnvironment.problem(with: passEnv) {
            throw ValidationError(problem)
        }
        if let resolutionCutoff, ResolutionCutoff(resolutionCutoff) == nil {
            throw ValidationError("--resolution-cutoff must be a date written YYYY-MM-DD; got '\(resolutionCutoff)'")
        }
    }

    func run() throws {
        let report: MatrixReport
        do {
            report = try makeReport()
        } catch let error as GitError {
            throw Self.usageError(error.description)
        } catch let error as MissingManifestError {
            throw Self.usageError(error.description)
        } catch let error as InvalidRevisionError {
            throw Self.usageError(error.description)
        } catch let error as MissingBaseError {
            throw Self.usageError(error.description)
        } catch let error as UnsupportedToolchainError {
            throw Self.usageError(error.localizedDescription)
        } catch let error as ConfigError {
            throw Self.usageError(error.description)
        }

        switch format {
        case .text:
            print(MatrixRenderer.text(report, all: all, fullProvenance: provenance), terminator: "")

        case .json:
            print(String(bytes: try MatrixRenderer.json(report), encoding: .utf8) ?? "")

        case .markdown:
            print(MarkdownComment.render(report), terminator: "")
        }
        if report.arms.contains(where: { $0.status == .infra }) {
            throw ExitCode(ExitStatus.partial.rawValue)
        }
    }

    private func makeReport() throws -> MatrixReport {
        let repository = try GitRepository.discover(containing: packagePath)
        let prefix = try repository.relativePrefix(of: packagePath)
        if head == nil {
            let dirty = try repository.dirtyTrackedPaths()
            if !dirty.isEmpty {
                let message = "working tree has uncommitted changes (IN-3); "
                    + "commit or stash them, or pass --head explicitly"
                let lines = [message] + dirty.map { "  \($0)" }
                throw Self.usageError(lines.joined(separator: "\n"))
            }
        }
        let selection = try revisions(in: repository)
        let (resolved, loaded) = try RunConfiguration.resolve(
            repository: repository, selection: selection, packagePrefix: ChangedPathDiff.normalisedPrefix(prefix),
            explicitPath: config, commandLine: ResolvedConfig.CommandLine(
                tier: tier, repetitions: `repeat`, watchdog: watchdog
            )
        )
        let settings = ArmSettings(
            scratchRoot: CleanCommand.scratchRoot,
            watchdog: resolved.watchdog,
            repetitions: resolved.repetitions,
            keepWorkspaces: keepWorkspaces,
            hybridRepetitions: repeatHybrid,
            repairRounds: repairRounds,
            hybridFull: hybridFull,
            pinned: resolved.pinned,
            passedVariables: SwiftBuildEnvironment.completed(passEnv),
            resolutionCutoff: resolutionCutoff.flatMap(ResolutionCutoff.init) ?? .runDate(),
            localeProbe: LocaleProbeCommand.launch
        )
        if keepWorkspaces {
            let line = "workspaces are kept under \(CleanCommand.scratchRoot) until `td-review clean --kept`"
            StandardError.write(line)
        }
        var request = MatrixRequest(
            repository: repository,
            selection: selection,
            packagePrefix: ChangedPathDiff.normalisedPrefix(prefix),
            tier: Tier(rawValue: resolved.tier) ?? .two,
            settings: settings,
            toolVersion: TDReview.configuration.version
        )
        request.config = resolved
        request.supportScope = supportScope
        StandardError.write(LocalRunWarning.text(selection))
        var report = try run(request)
        report.add(loaded)
        return report
    }

    /// Runs the matrix and says which step it is at, unless `--quiet` (E156). From here an interrupt is TD-Review's to
    /// handle, and it says that there is no report. After the run a Control-C only ends the printing.
    private func run(_ request: MatrixRequest) throws -> MatrixReport {
        let registry = CleanupRegistry.shared
        registry.register { StandardError.write("stopped before it was finished, so there is no report") }
        registry.installSignalHandlers()
        defer { registry.finish() }
        var request = request
        if !quiet {
            let progress = RunProgress()
            request.onStep = { step in
                // What an interrupt kills reads as a crash, and isn't one.
                registry.waitIfInterrupted()
                StandardError.write(progress.line(step))
            }
        }
        return try SwiftMatrixPipeline.run(request)
    }

    /// The two commits (IN-1). Before the builds: an error when they are the same one (E153), and a warning when the
    /// base isn't where the branch started (E134), as a run with the wrong base is best stopped at once.
    private func revisions(in repository: GitRepository) throws -> RevisionSelection {
        let selection = try RevisionSelection.resolve(in: repository, base: base, head: head)
        if let error = SameCommitError(selection, bothGiven: base != nil && head != nil) {
            throw Self.usageError(error.description)
        }
        selection.baseWarnings.forEach { StandardError.write("warning: \($0)") }
        return selection
    }

    private static func usageError(_ message: String) -> ExitCode {
        StandardError.write("error: \(message)")
        return ExitCode(ExitStatus.usageOrConfigError.rawValue)
    }
}
