import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// NFR-7, E13: the run directories under the scratch root, which run owns each, and the lock
/// files SwiftPM leaves in the system temporary directory for a run's workspaces.
public enum ScratchRuns {
    /// The file in a run directory that names the process running it, and when that started.
    static let ownerFile = "owner.pid"

    /// The file that says that the run's folder was kept on purpose, with `--keep-workspaces` (E135).
    private static let keptFile = "kept"
    /// The file with a line for each command TD-Review started: its session and when it started (E135).
    private static let sessionsFile = "sessions"

    /// Records the current process as the owner of the run directory `directory`, and whether the run is to be kept.
    public static func claim(_ directory: String, isKept: Bool = false) throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        if isKept {
            try Data().write(to: URL(fileURLWithPath: directory).appendingPathComponent(keptFile))
        }
        let owner = [String(getpid()), ProcessFacts.startTime(of: getpid())].compactMap(\.self).joined(separator: " ")
        try Data("\(owner)\n".utf8).write(to: URL(fileURLWithPath: directory).appendingPathComponent(ownerFile))
    }

    /// Whether the run in `directory` was made with `--keep-workspaces`.
    static func isKept(_ directory: String) -> Bool {
        FileManager.default.fileExists(atPath: directory + "/" + keptFile)
    }

    /// Notes the session of a command that was just started, for `td-review clean` if this TD-Review is killed (E135).
    /// Where it can't be written, `clean` stops nothing of it. The tested code can put anything in the file's place: a
    /// link isn't followed, and a pipe that nobody reads doesn't block.
    static func record(session leader: pid_t, in directory: String) {
        let flags = O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK
        let file = open(directory + "/" + sessionsFile, flags, 0o600)
        guard file >= 0 else {
            return
        }
        defer { close(file) }
        var facts = stat()
        guard fstat(file, &facts) == 0, facts.st_mode & S_IFMT == S_IFREG else {
            return
        }
        let line = Array("\(leader) \(ProcessFacts.startTime(of: leader) ?? "-")\n".utf8)
        _ = write(file, line, line.count)
    }

    /// The sessions noted in `directory`. Never the system's first process or a number that `kill` takes for a group.
    static func sessions(in directory: String) -> [(leader: pid_t, startTime: String)] {
        let text = (try? String(contentsOfFile: directory + "/" + sessionsFile, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: " ")
            guard fields.count == 2, let leader = pid_t(fields[0]), leader > 1 else {
                return nil
            }
            return (leader: leader, startTime: String(fields[1]))
        }
    }

    /// Whether the process that claimed `directory` still runs, under whatever name. Where the file doesn't
    /// say when it started, the process must be called `td-review`. A directory with no owner file is not live (a run
    /// that was killed before claiming it).
    public static func isLive(_ directory: String) -> Bool {
        let file = URL(fileURLWithPath: directory).appendingPathComponent(ownerFile)
        let fields = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(whereSeparator: \.isWhitespace)
        guard let pid = fields.first.flatMap({ pid_t($0) }), pid > 0, ProcessFacts.isRunning(pid) else {
            return false
        }
        if fields.count > 1 {
            return ProcessFacts.startTime(of: pid) == String(fields[1])
        }
        return command(of: pid)?.contains("td-review") ?? false
    }

    /// The lock files SwiftPM wrote in `temporary` for workspaces of the run `name` (its
    /// directory name): `…_td-review-arms_<name>_<arm>_workspace_….lock`.
    public static func lockFiles(ofRun name: String, in temporary: String) -> [String] {
        let marker = "td-review-arms_\(name)_"
        return ((try? FileManager.default.contentsOfDirectory(atPath: temporary)) ?? [])
            .filter { $0.contains(marker) && $0.hasSuffix(".lock") }
            .sorted()
            .map { URL(fileURLWithPath: temporary).appendingPathComponent($0).path }
    }

    /// The run names of every TD-Review lock file in `temporary`.
    public static func runsWithLockFiles(in temporary: String) -> Set<String> {
        let marker = "td-review-arms_"
        var names: Set<String> = []
        let files = (try? FileManager.default.contentsOfDirectory(atPath: temporary)) ?? []
        for file in files where file.hasSuffix(".lock") {
            guard let range = file.range(of: marker) else {
                continue
            }
            let rest = file[range.upperBound...]
            if let end = rest.firstIndex(of: "_") {
                names.insert(String(rest[..<end]))
            }
        }
        return names
    }

    /// Whether `path` is there and the user's own, and not a link. In a temporary directory that users share, another
    /// could put a folder there that names your processes as a run's.
    static func isOwnFolder(_ path: String) -> Bool {
        var facts = stat()
        return lstat(path, &facts) == 0 && facts.st_mode & S_IFMT == S_IFDIR && facts.st_uid == geteuid()
    }

    /// Whether something is at `path`, also a link to nothing.
    static func isPresent(_ path: String) -> Bool {
        var facts = stat()
        return lstat(path, &facts) == 0
    }

    static func command(of pid: pid_t) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-p", "\(pid)", "-o", "comm="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else {
            return nil
        }
        let data = pipe.readToEndAndClose()
        process.waitUntilExit()
        return String(bytes: data, encoding: .utf8)
    }
}
