import ArgumentParser
import Foundation
import TDReviewCorpus

/// `corpus frame` (network, E107): fetches SwiftPackageIndex/PackageList's `packages.json` at a
/// pinned commit, screens every URL with GitHub's GraphQL API through `gh`, and writes `frame.json`
/// and `frame-repos.jsonl`. Refuses once a draw exists, and refuses to replace a frame without
/// `--force`.
struct FrameCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "frame",
        abstract: "Build the sampling frame from the Swift Package Index package list (network, through gh)."
    )

    @OptionGroup var options: CorpusOptions

    @Option(name: .long, help: "The frame's day, YYYY-MM-DD (UTC), before today: the window ends on it. Required.")
    var asOf: String

    @Option(name: .long, help: "The package list's commit (40 hex digits). Default: its current main.")
    var packagelist: String?

    @Option(name: .long, help: "The window's length in days, ending on --as-of.")
    var windowDays = FrameRequest.defaultWindowDays

    @Option(name: .long, help: "The tuning split's share of repositories, in thousandths.")
    var tuningPermille = FrameRequest.defaultTuningPermille

    @Option(name: .long, help: "The frame seed. Default: PackageList@<package-list commit>.")
    var seed: String?

    @Flag(name: .long, help: "Replace an existing frame (never once a draw exists).")
    var force = false

    func validate() throws {
        guard CorpusDay(asOf) != nil else {
            throw ValidationError("--as-of must be a date spelled YYYY-MM-DD, not \(asOf)")
        }
        guard windowDays > 0 else {
            throw ValidationError("--window-days must be positive")
        }
        guard (0...1_000).contains(tuningPermille) else {
            throw ValidationError("--tuning-permille must be between 0 and 1000")
        }
        guard seed?.isEmpty != true, packagelist?.isEmpty != true else {
            throw ValidationError("--seed and --packagelist need a value; the value is empty")
        }
    }

    func run() throws {
        try CommandSupport.reporting {
            guard let day = CorpusDay(asOf) else {
                throw CorpusError.invalidInput("--as-of must be a date spelled YYYY-MM-DD, not \(asOf)")
            }
            let store = try options.store()
            let request = FrameRequest(
                asOf: day,
                packagelistCommit: packagelist,
                windowDays: windowDays,
                tuningPermille: tuningPermille,
                seed: seed,
                force: force,
                today: CommandSupport.todayUTC()
            )
            let frame = try CorpusOperations.buildFrame(
                request,
                host: GitHubCLIHost(),
                store: store,
                identity: try CommandSupport.identity(toolchain: false, store: store)
            )
            CommandSupport.print(CommandSummary.frame(frame, store: store))
        }
    }
}
