import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Runs a command as the leader of a session of its own, with its output in a file and an
/// inactivity watchdog (EX-9, SW-20, E16).
///
/// Activity is any growth of the log or of the request's activity files, or any change in
/// the session's set of processes. `swift test` buffers its console when it writes to a file,
/// so a Swift Testing run passes its event-stream file, and an XCTest `--parallel` run shows
/// progress as its test processes come and go.
///
/// When nothing happens for the request's timeout, the watchdog kills the command's
/// descendants, not the command: for `swift test` that kills the hung test process and leaves
/// SwiftPM alive to write the results of what did run. Descendants started after that are
/// killed as they appear; a command that has not exited after a grace period is killed with
/// its whole session. Processes orphaned in the session (a test's background child) are
/// killed as they are found, and whatever is left when the command exits is killed (NFR-7).
public enum SupervisedProcess {
    /// How long a command may take to exit after its descendants were killed.
    static let gracePeriod = 30.0
    static let pollInterval = 0.2
    /// How often the session's processes are listed.
    static let scanInterval = 1.0

    /// Runs `request` to completion and reports how it ended.
    public static func run(_ request: ProcessRequest) throws -> ProcessOutcome {
        let pid = try CleanupRegistry.shared.spawn { try spawn(request) }
        let session = ProcessSession(leader: pid)
        defer {
            session.killMembers(sparingLeader: false)
            CleanupRegistry.shared.unregister(session: pid)
        }
        var watch = ActivityWatch(paths: [request.logPath] + request.activityPaths)
        var lastActivity = Date()
        var lastScan = Date.distantPast
        var members: Set<pid_t> = []
        var killedAt: Date?
        while true {
            if let termination = reap(pid) {
                return ProcessOutcome(termination: termination, timedOut: killedAt != nil, logPath: request.logPath)
            }
            let now = Date()
            if watch.changed() {
                lastActivity = now
            }
            if now.timeIntervalSince(lastScan) >= scanInterval {
                lastScan = now
                session.killOrphans()
                let current = Set(session.members().map(\.pid))
                if current != members {
                    members = current
                    lastActivity = now
                }
                if killedAt != nil {
                    session.killMembers(sparingLeader: true)
                }
            }
            if let killedAt {
                if now.timeIntervalSince(killedAt) > gracePeriod {
                    session.killMembers(sparingLeader: false)
                }
            } else if let timeout = request.inactivityTimeout, now.timeIntervalSince(lastActivity) > timeout {
                killedAt = now
                session.killMembers(sparingLeader: true)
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
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID))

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
