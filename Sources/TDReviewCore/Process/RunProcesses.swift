import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// The processes that a dead run left, and those that only look like it (E135).
///
/// TD-Review notes the session of each command it starts in the run's folder (``ScratchRuns/record(session:in:)``). A
/// session whose leader is still that very process is the run's, with everything in it. Nothing else is stopped on a
/// guess: a shell, an editor or a `screen` that someone opened on the run's files works in the folder too.
struct RunProcesses {
    /// What became of them, each as ``described(_:)`` gives it.
    struct Result {
        var stopped: [String] = []
        /// The run's own that could not be stopped.
        var left: [String] = []
        var others: [String] = []
    }

    /// The run's own, to be stopped.
    var own: [pid_t] = []
    /// Others that work in the run's folder, or are in a session of the same number.
    var others: [pid_t] = []

    /// Those of the run in `directory`. `known` holds the sessions found to be the run's, for the next look: once its
    /// leader is stopped, a session can't be told any more.
    static func find(in directory: String, known: inout Set<pid_t>) -> Self {
        let recorded = ScratchRuns.sessions(in: directory)
        for session in recorded where ProcessFacts.startTime(of: session.leader) == session.startTime {
            known.insert(session.leader)
        }
        // A leader that ended by itself leaves its session's number to what it started, until the last of them ends.
        // Then the system may give that number to somebody else's, so these must work in the run's folder as well.
        let orphaned = Set(recorded.map(\.leader)).filter { !ProcessFacts.isRunning($0) }
        let folder = realPath(directory)
        let mine = getsid(0)
        var found = Self()
        for process in ProcessSession.processTable() where process.pid > 1 && process.pid != getpid() {
            let session = getsid(process.pid)
            guard session > 1 else {
                continue
            }
            let isInside = ProcessFacts.workingDirectory(of: process.pid).map { isPath($0, in: folder) } ?? false
            if session != mine, known.contains(session) || (orphaned.contains(session) && isInside) {
                found.own.append(process.pid)
            } else if isInside || orphaned.contains(session) {
                found.others.append(process.pid)
            }
        }
        return found
    }

    /// Stops the run's own, again until none is left, as one may start another meanwhile.
    static func stop(in directory: String, looks: Int = 30) -> Result {
        var known: Set<pid_t> = []
        // Without those that had ended before they could be stopped.
        var names: [pid_t: String] = [:]
        var found = Self()
        for look in 0..<looks {
            if look > 0 {
                Thread.sleep(forTimeInterval: 0.1)
            }
            found = find(in: directory, known: &known)
            guard !found.own.isEmpty else {
                break
            }
            for pid in found.own where names[pid] == nil && ProcessFacts.isRunning(pid) {
                names[pid] = described(pid)
            }
            found.own.forEach { kill($0, SIGKILL) }
        }
        let left = Set(found.own)
        return Result(
            stopped: names.keys.filter { !left.contains($0) }.sorted().compactMap { names[$0] },
            left: left.sorted().compactMap { names[$0] },
            others: found.others.sorted().map(described)
        )
    }

    /// `swift-test (93869)`.
    static func described(_ pid: pid_t) -> String {
        "\(ClassificationTextQuoting.quoted(ProcessFacts.name(of: pid) ?? "a process")) (\(pid))"
    }

    private static func isPath(_ path: String, in folder: String) -> Bool {
        path == folder || path.hasPrefix(folder + "/")
    }

    /// With links followed, as the system gives a working directory: macOS's `/var` is a link.
    private static func realPath(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
