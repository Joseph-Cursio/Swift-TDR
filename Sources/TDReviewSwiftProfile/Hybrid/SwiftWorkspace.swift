import Foundation
import TDReviewCore

/// SW-8: one production revision's workspace. It hosts the pure arm, then the hybrid: the
/// other revision's test tree is swapped in and the build reruns incrementally (production
/// code stays up to date). Every build passes `--build-system swiftbuild` and
/// `--no-color-diagnostics`, so all builds of a workspace share one flag set.
struct SwiftWorkspace {
    static let buildSystem = ["--build-system", "swiftbuild"]

    let production: Revision
    /// The exported repository root.
    let workspaceRoot: String
    let packageRoot: String
    /// Where build logs go.
    let logDirectory: String
    let settings: ArmSettings
    /// NFR-1, E89: the run's scratch scrub, applied before a failure log is bounded (NO-2).
    let scrubber: RunPathScrubber?
    /// NFR-15, SM-8 (E94): times each build; its readings go only to ``buildTime``.
    let clock: RunClock
    /// Which revision's test tree is on disk.
    var testsOnDisk: Revision
    /// Repair state per test tree, once entered.
    var states: [Revision: WorkspaceState] = [:]
    /// D20: per test tree, the names of the files a target reaches by several paths.
    var linkedNames: [Revision: LinkedFileNames] = [:]
    private(set) var builds = 0
    /// E94: every `swift build` process's wall seconds since the pipeline last took them
    /// (``takeBuildTime()``), the `--show-bin-path` query included.
    private(set) var buildTime = PhaseTime()
    private var binPath: String?
    /// E145: what each file held before the current repair changed it, by absolute path.
    var originals: [String: Data] = [:]

    init(
        production: Revision,
        workspaceRoot: String,
        packageRoot: String,
        logDirectory: String,
        settings: ArmSettings,
        scrubber: RunPathScrubber? = nil,
        clock: RunClock = .monotonic
    ) {
        self.production = production
        self.workspaceRoot = workspaceRoot
        self.packageRoot = packageRoot
        self.logDirectory = logDirectory
        self.settings = settings
        self.scrubber = scrubber
        self.clock = clock
        self.testsOnDisk = production
    }

    /// E94: the builds timed since the last call, which starts a new tally.
    mutating func takeBuildTime() -> PhaseTime {
        defer { buildTime = PhaseTime() }
        return buildTime
    }

    var paths: PackagePaths {
        PackagePaths(root: packageRoot, run: scrubber, linkedNames: linkedNames[testsOnDisk] ?? .empty)
    }

    // MARK: - Builds

    /// One `swift build`, with the developer's home (it needs their caches) and no variable but
    /// ``SwiftBuildEnvironment``'s (NFR-13).
    mutating func build(_ arguments: [String], label: String) -> BuildResult {
        builds += 1
        let log = FilePath.join(logDirectory, "builds/\(builds)-\(label).log")
        try? FileManager.default.createDirectory(atPath: FilePath.parent(log), withIntermediateDirectories: true)
        let start = clock.now()
        let outcome = try? SupervisedProcess.run(ProcessRequest(
            executable: "swift",
            arguments: ["build"] + arguments + Self.buildSystem + ["--no-color-diagnostics"],
            environment: SwiftBuildEnvironment.environment(requested: settings.passedVariables),
            directory: packageRoot,
            logPath: log,
            inactivityTimeout: settings.buildInactivity
        ))
        buildTime.add(clock.elapsed(since: start))
        let text = FileManager.default.contents(atPath: log).flatMap { String(bytes: $0, encoding: .utf8) } ?? ""
        let succeeded = outcome.map { $0.termination.succeeded && !$0.timedOut } ?? false
        return BuildResult(succeeded: succeeded, timedOut: outcome?.timedOut ?? false, log: text)
    }

    /// M0 finding: `swift test --skip-build` runs whatever bundles are on disk, even after a
    /// failed build. Deleting them first means any bundle present was linked by the last build.
    mutating func deleteBundles() {
        if binPath == nil {
            let shown = build(["--show-bin-path"], label: "bin-path")
            binPath = shown.log.split(separator: "\n").last { $0.hasPrefix("/") }.map(String.init)
        }
        guard let binPath, let names = try? FileManager.default.contentsOfDirectory(atPath: binPath) else {
            return
        }
        for name in names where name.hasSuffix(".xctest") {
            try? FileManager.default.removeItem(atPath: FilePath.join(binPath, name))
        }
    }
}
