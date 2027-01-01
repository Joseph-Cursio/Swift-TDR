import Foundation
import TDReviewCore

/// EX-4, SW-11: compile repair. What a build's diagnostics name is left out, and the build is tried again: single tests
/// where they hold the errors (E145), else whole files.
extension SwiftWorkspace {
    /// First entry into a test tree: ``attempt(_:)``, and again with whole files excluded where leaving single tests
    /// out gave no build or took something from other code (E145), so that no test loses a result to it.
    mutating func repair(_ scope: RepairScope) -> WorkspaceState {
        defer { originals = [:] }
        var current = scope.sharedFilesWhole { file in
            URL(fileURLWithPath: FilePath.join(packageRoot, file)).resolvingSymlinksInPath().path
        }
        var wholeFiles: [WholeFileRepair] = []
        while true {
            originals = [:]
            var state = attempt(current)
            guard let coarser = Self.coarser(current, after: state) else {
                state.wholeFiles = wholeFiles
                return state
            }
            wholeFiles += Self.wholeFiles(after: state, coarser: coarser)
            for (path, contents) in originals {
                HybridOverlay.write(contents, to: path)
            }
            current = coarser
        }
    }

    /// E145: what `coarser` empties whole that `state` left tests out of, and why.
    static func wholeFiles(after state: WorkspaceState, coarser: RepairScope) -> [WholeFileRepair] {
        guard state.neededFiles.isEmpty else { return [WholeFileRepair(files: Array(state.neededFiles))] }
        let files = Set(state.rounds.flatMap(\.leftOut).map(\.file)).filter { coarser.tests[$0] == nil }
        if state.failedAfterRepair {
            return [WholeFileRepair(files: Array(files), buildFailure: "the last build failed")]
        }
        return state.failedTargets.sorted { $0.key < $1.key }.compactMap { target, reason in
            let inTarget = files.filter { $0.hasPrefix((coarser.testTargets[target] ?? "") + "/") }
            return inTarget.isEmpty ? nil : WholeFileRepair(files: Array(inTarget), buildFailure: reason)
        }
    }

    /// E145: the scope to repair again with after `state`, or `nil` when `state` stands: files are excluded whole
    /// where other code needs a left-out test, in each target that was given up after a test was left out of it, or in
    /// all of them when the last build failed.
    static func coarser(_ scope: RepairScope, after state: WorkspaceState) -> RepairScope? {
        guard state.neededFiles.isEmpty else { return scope.wholeFiles(state.neededFiles) }
        let files = Set(state.rounds.flatMap(\.leftOut).map(\.file))
        guard !files.isEmpty else { return nil }
        if state.failedAfterRepair { return scope.wholeFiles() }
        let targets = state.failedTargets.keys.filter { target in
            files.contains { $0.hasPrefix((scope.testTargets[target] ?? "") + "/") }
        }
        return targets.isEmpty ? nil : targets.reduce(scope) { $0.wholeFiles(of: $1) }
    }

    /// One whole build, then each unsettled test target alone, excluding what its diagnostics name, up to the round
    /// limit per target; then a final whole build that must succeed.
    private mutating func attempt(_ scope: RepairScope) -> WorkspaceState {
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
        let errors = reading.errors.filter { scope.isExcludable($0.path) }
        exclude(errors, scope: scope, round: 1, target: nil, into: &state)
        repairTargets(scope, into: &state)
        guard state.failure == nil, state.neededFiles.isEmpty else {
            return state
        }
        deleteBundles()
        let last = build(["--build-tests"], label: "final")
        if !last.succeeded {
            state.failure = "the workspace did not build after repair"
            state.failedAfterRepair = true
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
                state.neededFiles = filesNeeded(reading.errors, scope: scope, state: state)
                guard state.neededFiles.isEmpty else {
                    return
                }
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
                let round = (rounds[target] ?? 1) + (giveUp ? 1 : 0)
                exclude(excluded, scope: scope, round: round, target: target, into: &state)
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

    /// E145: the files whose left-out tests other code needs, by the `errors` of a build without them.
    private func filesNeeded(_ errors: [BuildError], scope: RepairScope, state: WorkspaceState) -> Set<String> {
        guard !state.leftOut.isEmpty else { return [] }
        let target = { (file: String) in scope.testTargets.first { file.hasPrefix($0.value + "/") }?.key }
        return LeftOutTestUse.files(
            needing: state.leftOut, tests: scope.tests, errors: errors, target: target
        ) { file, line in
            let contents = FileManager.default.contents(atPath: FilePath.join(packageRoot, file)) ?? Data()
            let lines = String(bytes: contents, encoding: .utf8)?.split(
                omittingEmptySubsequences: false, whereSeparator: \.isNewline
            )
            return lines.flatMap { $0.indices.contains(line - 1) ? String($0[line - 1]) : nil } ?? ""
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

    private mutating func exclude(
        _ errors: [BuildError], scope: RepairScope, round: Int, target: String?, into state: inout WorkspaceState
    ) {
        var files: [String] = []
        var tests: [LeftOutTest] = []
        errors.forEach { state.record($0) }
        for (path, found) in Dictionary(grouping: errors, by: \.path).sorted(by: { $0.key < $1.key })
            where !state.excluded.contains(path) {
            if let left = leaveOut(Set(found.map(\.line)), of: path, scope: scope, into: &state) {
                tests += left
                continue
            }
            state.excluded.insert(path)
            state.leftOut[path] = nil
            files.append(path)
            empty(FilePath.join(packageRoot, path))
        }
        if !files.isEmpty || !tests.isEmpty {
            state.rounds.append(RepairRound(
                number: round, target: target, excluded: files, diagnostics: errors.count, leftOut: tests
            ))
        }
    }

    /// E145: leaves out of `path` the tests that hold the errors on `lines`, and says which; `nil`, with the file as it
    /// was, when an error is outside the tests still in it.
    private mutating func leaveOut(
        _ lines: Set<Int>, of path: String, scope: RepairScope, into state: inout WorkspaceState
    ) -> [LeftOutTest]? {
        let before = state.leftOut[path] ?? []
        let tests = (scope.tests[path] ?? []).filter { !before.contains($0.span) }
        let file = FilePath.join(packageRoot, path)
        guard let holders = TestRemoval.holders(of: lines, in: tests),
              let contents = FileManager.default.contents(atPath: file),
              let source = String(bytes: contents, encoding: .utf8),
              let rest = TestRemoval.text(source, leavingOut: holders) else {
            return nil
        }
        originals[file] = originals[file] ?? contents
        HybridOverlay.write(Data(rest.utf8), to: file)
        state.leftOut[path] = before.union(holders)
        return tests.filter { holders.contains($0.span) }.map { LeftOutTest(test: $0.name, file: path) }
    }

    /// Empties the file at the absolute `path`, keeping what it held for another attempt (E145).
    private mutating func empty(_ path: String) {
        if originals[path] == nil {
            originals[path] = FileManager.default.contents(atPath: path)
        }
        HybridOverlay.truncate(path)
    }

    private mutating func fail(_ target: String, root: String, reason: String, into state: inout WorkspaceState) {
        state.failedTargets[target] = reason
        state.emptiedRoots.append(root)
        for file in HybridOverlay.swiftFiles(under: FilePath.join(packageRoot, root)) {
            empty(file)
        }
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

    /// Re-entry into a test tree repaired before, as its revision has it: its exclusions are applied again and one
    /// whole build must succeed (the cells of a re-entry that does not build read INFRA).
    mutating func reapply(_ state: WorkspaceState) -> Bool {
        for file in state.excluded.sorted() {
            HybridOverlay.truncate(FilePath.join(packageRoot, file))
        }
        for (path, spans) in state.leftOut.sorted(by: { $0.key < $1.key }) {
            let file = FilePath.join(packageRoot, path)
            guard let contents = FileManager.default.contents(atPath: file),
                  let source = String(bytes: contents, encoding: .utf8),
                  let rest = TestRemoval.text(source, leavingOut: spans) else {
                return false
            }
            HybridOverlay.write(Data(rest.utf8), to: file)
        }
        for root in state.emptiedRoots {
            HybridOverlay.truncateSwiftFiles(under: FilePath.join(packageRoot, root))
        }
        deleteBundles()
        return build(["--build-tests"], label: "reentry").succeeded
    }
}
