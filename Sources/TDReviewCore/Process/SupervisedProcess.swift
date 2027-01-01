import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Runs a command as the leader of a session of its own, with its output in a file and an
/// inactivity watchdog (EX-9, SW-20, E16). The command starts with the signals TD-Review handles at their
/// default dispositions and no blocked signals, whatever TD-Review's own handlers set (E103, E132).
///
/// Activity is any growth of the log or of the request's activity files, any change in the
/// entries under its activity directories (E110), or any change in the session's set of processes.
/// `swift test` buffers its console when it writes to a file, and under swiftbuild writes its
/// event-stream file only at exit, so a Swift Testing run passes its test targets' live streams
/// under its `TMPDIR`; an XCTest `--parallel` run shows progress as its test processes come and go.
///
/// When nothing happens for the request's timeout, the watchdog kills the command's
/// descendants, not the command: for `swift test` that kills the hung test process and leaves
/// SwiftPM alive to write the results of what did run. Descendants started after that are
/// killed at the next scan of the session, and the outcome records when the watchdog fired
/// (E111); a command that has not exited after a grace period is killed with its whole session.
/// Processes orphaned in the session (a test's background child) are killed as they are found,
/// and whatever is left when the command exits is killed (NFR-7).
///
/// Every deadline is read from a ``SupervisionClock`` that stops while the machine sleeps (E95):
/// the processes are frozen with it, so a sleep is not inactivity.
public enum SupervisedProcess {
    /// How long a command may take to exit after its descendants were killed (on the supervision
    /// clock, E95).
    static let gracePeriod = 30.0
    static let pollInterval = 0.2
    /// How often the session's processes are listed.
    static let scanInterval = 1.0

    #if canImport(Darwin)
    private static let newSession = POSIX_SPAWN_SETSID
    #else
    /// glibc's `POSIX_SPAWN_SETSID`, which its header hides without `_GNU_SOURCE` (SW-26).
    private static let newSession: Int32 = 0x80
    #endif

    /// Runs `request` to completion and reports how it ended. Inactivity, the grace period and the
    /// scan interval are measured on `clock`, which by default stops while the machine sleeps
    /// (SW-20, E95): a command frozen with the machine is not killed as stalled when it wakes.
    public static func run(_ request: ProcessRequest, clock: SupervisionClock = .awake) throws -> ProcessOutcome {
        let pid = try CleanupRegistry.shared.spawn { try spawn(request) }
        let session = ProcessSession(leader: pid)
        defer {
            session.killMembers(sparingLeader: false)
            CleanupRegistry.shared.unregister(session: pid)
        }
        var watch = ActivityWatch(
            paths: [request.logPath] + request.activityPaths, directories: request.activityDirectories
        )
        var watchdog = Watchdog(
            timeout: request.inactivityTimeout, gracePeriod: gracePeriod, scanInterval: scanInterval, start: clock.now()
        )
        var members: Set<pid_t> = []
        var stoppedAt: Double?
        while true {
            if let termination = reap(pid) {
                return ProcessOutcome(
                    termination: termination, timedOut: watchdog.fired, logPath: request.logPath, stoppedAt: stoppedAt
                )
            }
            let now = clock.now()
            if watch.changed() {
                watchdog.activity(at: now)
            }
            if watchdog.scanDue(at: now) {
                session.killOrphans()
                let current = Set(session.members().map(\.pid))
                if current != members {
                    members = current
                    watchdog.activity(at: now)
                }
                if watchdog.fired {
                    session.killMembers(sparingLeader: true)
                }
            }
            switch watchdog.action(at: now) {
            case .wait:
                break

            case .killDescendants:
                // E111: the wall-clock time, before the kill, for readers of what ran after it.
                stoppedAt = Date().timeIntervalSince1970
                session.killMembers(sparingLeader: true)

            case .killSession:
                session.killMembers(sparingLeader: false)
            }
            Thread.sleep(forTimeInterval: pollInterval)
        }
    }

    /// The termination of `pid`, or `nil` while it runs.
    private static func reap(_ pid: pid_t) -> ProcessTermination? {
        var status: Int32 = 0
        let result = waitpid(pid, &status, WNOHANG)
        guard result == pid else {
            return nil
        }
        let signal = status & 0x7F
        if signal == 0 {
            return .exited((status >> 8) & 0xFF)
        }
        return .signalled(signal)
    }

    private static func spawn(_ request: ProcessRequest) throws -> pid_t {
        let command = ([request.executable] + request.arguments).joined(separator: " ")
        guard let executable = resolve(request.executable, path: request.environment["PATH"]) else {
            throw ProcessError(command: command, reason: "\(request.executable) not found on PATH")
        }
        #if canImport(Darwin)
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        #else
        var actions = posix_spawn_file_actions_t()
        var attributes = posix_spawnattr_t()
        #endif
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 1, request.logPath, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        posix_spawn_file_actions_adddup2(&actions, 1, 2)
        posix_spawn_file_actions_addchdir_np(&actions, request.directory)

        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        // E103 (EX-11, E15): `CleanupRegistry` ignores the signals it handles in TD-Review, and an ignored
        // disposition survives `posix_spawn` and `exec`, so reset them to the default. A child also
        // inherits the spawning thread's mask, and libdispatch and Swift concurrency threads block them,
        // so it starts with nothing blocked.
        var defaults = sigset_t()
        sigemptyset(&defaults)
        for signalNumber in CleanupRegistry.handledSignals {
            sigaddset(&defaults, signalNumber)
        }
        posix_spawnattr_setsigdefault(&attributes, &defaults)
        var mask = sigset_t()
        sigemptyset(&mask)
        posix_spawnattr_setsigmask(&attributes, &mask)
        var flags = newSession | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK
        #if canImport(Darwin)
        // E108: the command gets standard input, output and error and no other descriptor TD-Review
        // holds, close-on-exec or not.
        flags |= POSIX_SPAWN_CLOEXEC_DEFAULT
        #endif
        posix_spawnattr_setflags(&attributes, Int16(flags))

        let argv = ([executable] + request.arguments).map { strdup($0) } + [nil]
        let envp = request.environment.sorted { $0.key < $1.key }.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            argv.forEach { free($0) }
            envp.forEach { free($0) }
        }
        var pid: pid_t = 0
        let status = posix_spawn(&pid, executable, &actions, &attributes, argv, envp)
        guard status == 0 else {
            throw ProcessError(command: command, reason: String(cString: strerror(status)))
        }
        return pid
    }

    /// `name` if it is a path, else the first executable `name` on `path`.
    static func resolve(_ name: String, path: String?) -> String? {
        if name.contains("/") {
            return FileManager.default.isExecutableFile(atPath: name) ? name : nil
        }
        for directory in (path ?? "/usr/bin:/bin").split(separator: ":") {
            let candidate = "\(directory)/\(name)"
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }
}
