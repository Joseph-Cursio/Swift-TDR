import Foundation
import RevidCore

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

    // MARK: - Repair (EX-4, SW-11)

    /// First entry into a test tree: one whole build, then each unsettled test target alone,
    /// excluding the files its diagnostics name, up to the round limit per target; then a
    /// final whole build that must succeed.
    mutating func repair(_ scope: RepairScope) -> WorkspaceState {
        var state = WorkspaceState()
        deleteBundles()
        let first = build(["--build-tests"], label: "round-1")
        guard !first.succeeded else {
            return state
        }
        guard !first.timedOut else {
            state.failure = "the build showed no progress for \(Int(settings.buildInactivity)) s and was stopped"
            return state
        }
        let reading = SwiftBuildLogParser.read(first.log, paths: paths)
        guard recordOutside(reading, scope: scope, log: first.log, into: &state) else {
            return state
        }
        exclude(reading.errors.filter { scope.isExcludable($0.path) }, round: 1, target: nil, into: &state)
        repairTargets(scope, into: &state)
        guard state.failure == nil else {
            return state
        }
        deleteBundles()
        let last = build(["--build-tests"], label: "final")
        if !last.succeeded {
            state.failure = "the workspace did not build after repair"
            state.failureDiagnostics = BuildDiagnostics.errors(in: last.log, paths: paths)
            state.failureLog = CellResult.boundedLog(paths.scrub(BuildDiagnostics.plain(last.log)))
        }
        return state
    }

    /// Rounds 2…N, per test target, in name order; a support file's exclusion requeues the
    /// settled targets that depend on it.
    private mutating func repairTargets(_ scope: RepairScope, into state: inout WorkspaceState) {
        var queue = scope.testTargets.keys.sorted()
        var settled: Set<String> = []
        var rounds = Dictionary(uniqueKeysWithValues: queue.map { ($0, 1) })
        while let target = queue.first {
            queue.removeFirst()
            while state.failedTargets[target] == nil, !settled.contains(target) {
                touchRemaining(scope)
                let result = build(["--target", target], label: "\(target)-\(rounds[target] ?? 1)")
                if result.succeeded {
                    settled.insert(target)
                    break
                }
                let reading = SwiftBuildLogParser.read(result.log, paths: paths)
                guard result.timedOut || recordOutside(reading, scope: scope, log: result.log, into: &state) else {
                    return
                }
                let fresh = reading.errors.filter { scope.isExcludable($0.path) && !state.excluded.contains($0.path) }
                let reason = Self.giveUpReason(
                    timedOut: result.timedOut, freshErrors: fresh.count, round: rounds[target] ?? 1,
                    limit: settings.repairRounds, hasLinkError: reading.hasLinkError
                )
                let giveUp = reason != nil
                rounds[target, default: 1] += giveUp ? 0 : 1
                // A support file's errors are excluded even when the target is given up: other
                // targets build against it, and the final whole build must not meet them.
                let excluded = giveUp ? fresh.filter { !scope.dependents(ofSupportFile: $0.path).isEmpty } : fresh
                exclude(excluded, round: (rounds[target] ?? 1) + (giveUp ? 1 : 0), target: target, into: &state)
                for dependent in Set(excluded.flatMap { scope.dependents(ofSupportFile: $0.path) }).sorted()
                    where settled.contains(dependent) {
                    settled.remove(dependent)
                    queue.append(dependent)
                }
                if let reason {
                    fail(target, root: scope.testTargets[target] ?? "", reason: reason, into: &state)
                    break
                }
            }
        }
    }

    /// SW-11, EX-4: why a per-target repair round gives the target up (DNC(target)), or `nil`
    /// to exclude the `freshErrors` new files and build it again. A stopped build, a round
    /// with nothing new to exclude (a link error or an error with no location), and round
    /// `limit` reached all give up.
    static func giveUpReason(timedOut: Bool, freshErrors: Int, round: Int, limit: Int, hasLinkError: Bool) -> String? {
        if timedOut {
            return "the build showed no progress"
        }
        if freshErrors == 0 {
            return hasLinkError ? "link error" : "no location"
        }
        return round >= limit ? "round limit (\(limit))" : nil
    }

    /// A located error outside the repair scope means the production code (or a target the
    /// arm does not swap) does not build: records it and returns `false`.
    private func recordOutside(
        _ reading: BuildLogReading, scope: RepairScope, log: String, into state: inout WorkspaceState
    ) -> Bool {
        Self.recordOutside(reading, scope: scope, log: log, paths: paths, into: &state)
    }

    /// ``recordOutside(_:scope:log:into:)`` for `paths`. E100: the error that names the failure comes
    /// first in the diagnostics, ahead of an excludable test-file error the log printed before it.
    static func recordOutside(
        _ reading: BuildLogReading,
        scope: RepairScope,
        log: String,
        paths: PackagePaths,
        into state: inout WorkspaceState
    ) -> Bool {
        let outside = reading.errors.filter { !scope.isExcludable($0.path) }
        guard let first = outside.first else {
            return true
        }
        state.failure = "\(first.path) does not build"
        state.failureDiagnostics = BuildDiagnostics.errors(in: log, paths: paths, deciding: first)
        state.failureLog = CellResult.boundedLog(paths.scrub(BuildDiagnostics.plain(log)))
        return false
    }

    private func exclude(_ errors: [BuildError], round: Int, target: String?, into state: inout WorkspaceState) {
        var files: [String] = []
        for error in errors {
            state.record(error)
            if state.excluded.insert(error.path).inserted {
                files.append(error.path)
                HybridOverlay.truncate(FilePath.join(packageRoot, error.path))
            }
        }
        if !files.isEmpty {
            state.rounds.append(RepairRound(number: round, target: target, excluded: files, diagnostics: errors.count))
        }
    }

    private func fail(_ target: String, root: String, reason: String, into state: inout WorkspaceState) {
        state.failedTargets[target] = reason
        state.emptiedRoots.append(root)
        HybridOverlay.truncateSwiftFiles(under: FilePath.join(packageRoot, root))
    }

    /// M0 finding: after an exclusion, callers compiled against the excluded file keep stale
    /// objects and fail at link time; touching the remaining sources recompiles them.
    private func touchRemaining(_ scope: RepairScope) {
        let now = Date()
        for root in scope.roots {
            for file in HybridOverlay.swiftFiles(under: FilePath.join(packageRoot, root)) {
                try? FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: file)
            }
        }
    }

    /// Re-entry into a test tree repaired before: its exclusions are applied again and one
    /// whole build must succeed (the cells of a re-entry that does not build read INFRA).
    mutating func reapply(_ state: WorkspaceState) -> Bool {
        for file in state.excluded.sorted() {
            HybridOverlay.truncate(FilePath.join(packageRoot, file))
        }
        for root in state.emptiedRoots {
            HybridOverlay.truncateSwiftFiles(under: FilePath.join(packageRoot, root))
        }
        deleteBundles()
        return build(["--build-tests"], label: "reentry").succeeded
    }
}
