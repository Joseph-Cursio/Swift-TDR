import Foundation
@testable import TDReviewCore
import Testing

/// A temporary directory with runs, and processes that end with the test.
final class CleanerPlace {
    let temporary = FileManager.default.temporaryDirectory
        .appendingPathComponent("td-review-clean-\(UUID().uuidString)")
    var root: String { temporary.appendingPathComponent("td-review-arms").path }
    private var started: [pid_t] = []

    deinit {
        for pid in started {
            // With what it started: a process that goes on would also keep the test run from ending.
            ProcessSession(leader: pid).killMembers(sparingLeader: true)
            kill(pid, SIGKILL)
            waitpid(pid, nil, 0)
        }
        try? FileManager.default.removeItem(at: temporary)
    }

    /// A run whose TD-Review is gone.
    func run(_ name: String, isKept: Bool = false) throws -> String {
        let directory = root + "/" + name
        try ScratchRuns.claim(directory, isKept: isKept)
        try Data("99999999\n".utf8).write(to: URL(fileURLWithPath: directory + "/owner.pid"))
        return directory
    }

    /// A shell that leads a session of its own, as every command of TD-Review's does, and runs `script` in `directory`.
    func start(_ script: String, in directory: String) throws -> pid_t {
        var attributes: posix_spawnattr_t?
        var actions: posix_spawn_file_actions_t?
        posix_spawnattr_init(&attributes)
        posix_spawn_file_actions_init(&actions)
        defer {
            posix_spawnattr_destroy(&attributes)
            posix_spawn_file_actions_destroy(&actions)
        }
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID))
        posix_spawn_file_actions_addchdir_np(&actions, directory)
        for stream: Int32 in 0...2 {
            posix_spawn_file_actions_addopen(&actions, stream, "/dev/null", O_RDWR, 0)
        }
        let words = ["/bin/sh", "-c", script].map { strdup($0) }
        defer { words.forEach { free($0) } }
        var pid: pid_t = 0
        try #require(posix_spawn(&pid, "/bin/sh", &actions, &attributes, words + [nil], environ) == 0)
        started.append(pid)
        return pid
    }

    /// A lock file as SwiftPM makes one for the run `name`.
    func lock(_ name: String) throws -> String {
        let folder = try #require(realpath(temporary.path, nil))
        defer { free(folder) }
        let start = String(cString: folder).replacing("/", with: "_")
        let lock = "\(start)_td-review-arms_\(name)_base_workspace_.build.lock"
        let path = temporary.appendingPathComponent(lock).path
        try Data().write(to: URL(fileURLWithPath: path))
        return path
    }

    func cleaner(kept: Bool = false, dry: Bool = false) -> RunCleaner {
        RunCleaner(
            root: root, locks: BuildLocks(root: root, directories: [temporary.path]), includesKept: kept, isDryRun: dry
        )
    }

    func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: root + "/" + name)
    }
}
