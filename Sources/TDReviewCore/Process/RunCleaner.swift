import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// `td-review clean` (NFR-7, E135): stops what killed runs left running, and removes their folders and lock files. It
/// leaves a run alone while its TD-Review runs, and the folder of one kept with `--keep-workspaces` unless asked.
public struct RunCleaner {
    /// What it did, a line for each run and a last one for all.
    public struct Outcome {
        /// For the user, to be printed.
        public var lines: [String] = []
        /// Whether something couldn't be stopped or removed.
        public var hasFailed = false
        /// The runs whose folder is still there, though it should be gone.
        var notRemoved = 0
    }

    private enum State {
        case live, kept, dead
        /// Not a folder of the user's own, so not a run.
        case foreign
    }

    /// The folder with the runs' folders.
    let root: String
    /// SwiftPM's lock files for them, which aren't in their folders.
    let locks: BuildLocks
    /// Also removes kept runs.
    var includesKept = false
    /// Only says what it would do.
    var isDryRun = false

    /// A cleaner for the runs in `root`.
    public init(root: String, locks: BuildLocks, includesKept: Bool = false, isDryRun: Bool = false) {
        self.root = root
        self.locks = locks
        self.includesKept = includesKept
        self.isDryRun = isDryRun
    }

    /// Cleans up and says what it did, or would do. `report` gets each line as soon as it is true, as many runs or
    /// large ones take a while.
    public func clean(now: Date = Date(), report: (String) -> Void = { _ in }) -> Outcome {
        var outcome = Outcome()
        func say(_ line: String) {
            outcome.lines.append(line)
            report(line)
        }
        guard !ScratchRuns.isPresent(root) || ScratchRuns.isOwnFolder(root) else {
            outcome.hasFailed = true
            say("\(root) is a link or not your own, so nothing was done")
            return outcome
        }
        // Before anything else: a run that starts from now on has lock files too.
        let locked = Set(locks.byRun().keys)
        var names: [String] = []
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: root).sorted()
        } catch where ScratchRuns.isPresent(root) {
            outcome.hasFailed = true
            say("could not read \(root): \(Self.reason(error))")
            return outcome
        } catch {
            // No run yet.
        }
        var counts: [State: Int] = [:]
        var live: Set<String> = []
        for name in names {
            let state = state(of: root + "/" + name)
            counts[state, default: 0] += 1
            switch state {
            case .live:
                live.insert(name)
                say("\(ClassificationTextQuoting.quoted(name)): a running TD-Review owns it")

            case .foreign:
                // One that ended by itself since the folder was read is gone.
                if ScratchRuns.isPresent(root + "/" + name) {
                    say("\(ClassificationTextQuoting.quoted(name)): left, as it is no folder of yours")
                }

            case .kept, .dead:
                say(cleanRun(name, isKept: state == .kept, now: now, outcome: &outcome))
            }
        }
        let unlocked = removeLocks(of: locked.subtracting(live))
        for line in unlocked.problems {
            outcome.hasFailed = true
            say(line)
        }
        say(summary(counts, notRemoved: outcome.notRemoved, locks: unlocked.removed))
        return outcome
    }

    /// Stops what the run left and removes its folder, unless it is kept. The line that says so.
    private func cleanRun(_ name: String, isKept: Bool, now: Date, outcome: inout Outcome) -> String {
        let directory = root + "/" + name
        var parts = [Self.facts(directory, now: now)] + processes(in: directory, outcome: &outcome)
        if isKept {
            parts.append("kept with --keep-workspaces (--kept removes it)")
        } else if let problem = remove(directory) {
            outcome.hasFailed = true
            outcome.notRemoved += 1
            parts.append("could not be removed: \(problem)")
        } else {
            parts.append(isDryRun ? "would be removed" : "removed")
        }
        return "\(ClassificationTextQuoting.quoted(name)): \(parts.joined(separator: "; "))"
    }

    private func state(of directory: String) -> State {
        guard ScratchRuns.isOwnFolder(directory) else {
            return .foreign
        }
        if ScratchRuns.isLive(directory) {
            return .live
        }
        return ScratchRuns.isKept(directory) && !includesKept ? .kept : .dead
    }

    /// Stops the run's processes, and says so.
    private func processes(in directory: String, outcome: inout Outcome) -> [String] {
        var parts: [String] = []
        var others: [String]
        if isDryRun {
            var known: Set<pid_t> = []
            let found = RunProcesses.find(in: directory, known: &known)
            others = found.others.map(RunProcesses.described)
            if !found.own.isEmpty {
                parts.append("would stop \(found.own.map(RunProcesses.described).joined(separator: ", "))")
            }
        } else {
            let result = RunProcesses.stop(in: directory)
            others = result.others
            if !result.stopped.isEmpty {
                parts.append("stopped \(result.stopped.joined(separator: ", "))")
            }
            if !result.left.isEmpty {
                outcome.hasFailed = true
                parts.append("could not stop \(result.left.joined(separator: ", "))")
            }
        }
        if !others.isEmpty {
            parts.append("not stopped, as it may be yours: \(others.joined(separator: ", "))")
        }
        return parts
    }

    /// Why it couldn't, or `nil`. Tried again, as a process that was just stopped may have written one more file, and a
    /// test may have made a folder read-only.
    private func remove(_ directory: String) -> String? {
        guard !isDryRun else {
            return nil
        }
        var problem: String?
        for attempt in 0..<3 {
            if attempt > 0 {
                Thread.sleep(forTimeInterval: 0.2)
                Self.makeWritable(directory)
            }
            do {
                try FileManager.default.removeItem(atPath: directory)
                return nil
            } catch {
                // Another clean may have removed it.
                guard ScratchRuns.isPresent(directory) else {
                    return nil
                }
                problem = Self.reason(error)
            }
        }
        let file = Self.stuckFile(in: directory).map { " (\(ClassificationTextQuoting.quoted($0)))" } ?? ""
        return problem.map { $0 + file }
    }

    /// Lets the user remove what is in `folder`, and in the folders in it. Links aren't followed.
    private static func makeWritable(_ folder: String) {
        guard ScratchRuns.isOwnFolder(folder) else {
            return
        }
        chmod(folder, 0o700)
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] {
            makeWritable(folder + "/" + name)
        }
    }

    /// Removes the files in `directory` one by one until one stays: `workspace/a.txt`. The system's own error names
    /// only the folder.
    private static func stuckFile(in directory: String) -> String? {
        let files = FileManager.default.enumerator(atPath: directory)
        while let file = files?.nextObject() as? String {
            let isFolder = files?.fileAttributes?[.type] as? FileAttributeType == .typeDirectory
            if !isFolder, unlink(directory + "/" + file) != 0, ScratchRuns.isPresent(directory + "/" + file) {
                return file
            }
        }
        return nil
    }

    /// The system's words for `error`.
    private static func reason(_ error: any Error) -> String {
        let problem = error as NSError
        let cause = (problem.userInfo[NSUnderlyingErrorKey] as? NSError) ?? problem
        return ClassificationTextQuoting.quoted(
            cause.domain == NSPOSIXErrorDomain ? String(cString: strerror(Int32(cause.code)))
                : cause.localizedDescription
        )
    }

    private func removeLocks(of runs: Set<String>) -> (removed: Int, problems: [String]) {
        var removed = 0
        var problems: [String] = []
        // Read again, as what a run left running may have made another since.
        let found = runs.isEmpty ? [:] : locks.byRun()
        for path in runs.sorted().flatMap({ found[$0] ?? [] }) {
            do {
                if !isDryRun {
                    try FileManager.default.removeItem(atPath: path)
                }
                removed += 1
            } catch where ScratchRuns.isPresent(path) {
                let name = ClassificationTextQuoting.quoted(URL(fileURLWithPath: path).lastPathComponent)
                problems.append("\(name): could not be removed: \(Self.reason(error))")
            } catch {
                // Gone already.
            }
        }
        return (removed, problems)
    }

    private func summary(_ counts: [State: Int], notRemoved: Int, locks: Int) -> String {
        let removed = (counts[.dead] ?? 0) - notRemoved
        var text = "\(isDryRun ? "would remove" : "removed") \(removed) run director\(removed == 1 ? "y" : "ies") "
            + "from \(root)"
        if locks > 0 {
            text += " and \(locks) SwiftPM lock file\(locks == 1 ? "" : "s")"
        }
        if notRemoved > 0 {
            text += "; \(notRemoved) could not be removed"
        }
        if let live = counts[.live] {
            text += "; left \(live) that a running TD-Review owns"
        }
        if let kept = counts[.kept] {
            text += "; left \(kept) kept with --keep-workspaces"
        }
        return text
    }

    // MARK: - Age and size

    /// `started 3 min ago, 64 MB`.
    private static func facts(_ directory: String, now: Date) -> String {
        let owner = directory + "/" + ScratchRuns.ownerFile
        let dates = [owner, directory].compactMap {
            (try? FileManager.default.attributesOfItem(atPath: $0))?[.modificationDate] as? Date
        }
        let age = dates.first.map { "started \(Self.age(now.timeIntervalSince($0))) ago, " } ?? ""
        return age + size(bytes(in: directory))
    }

    static func age(_ seconds: Double) -> String {
        let units = [("d", 86_400.0), ("h", 3_600.0), ("min", 60.0)]
        let (unit, length) = units.first { seconds >= $0.1 } ?? ("s", 1)
        return "\(Int(max(0, seconds) / length)) \(unit)"
    }

    static func size(_ bytes: Int) -> String {
        let units = [("GB", 1_000_000_000), ("MB", 1_000_000), ("KB", 1_000)]
        guard let (unit, length) = units.first(where: { bytes >= $0.1 }) else {
            return "\(bytes) bytes"
        }
        return "\(bytes / length) \(unit)"
    }

    /// What its files take on the disk: a build makes files that say they have gigabytes, and links a file twice.
    /// Without following links.
    static func bytes(in directory: String) -> Int {
        guard let files = FileManager.default.enumerator(atPath: directory) else {
            return 0
        }
        var total = 0
        var linked: Set<[UInt64]> = []
        for case let file as String in files {
            var facts = stat()
            guard lstat(directory + "/" + file, &facts) == 0 else {
                continue
            }
            let isFolder = facts.st_mode & S_IFMT == S_IFDIR
            if !isFolder, facts.st_nlink > 1,
               !linked.insert([UInt64(truncatingIfNeeded: facts.st_dev), UInt64(facts.st_ino)]).inserted {
                continue
            }
            total += Int(facts.st_blocks) * 512
        }
        return total
    }
}
