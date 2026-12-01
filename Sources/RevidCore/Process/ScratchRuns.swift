import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// NFR-7, E13: the run directories under the scratch root, which run owns each, and the lock
/// files SwiftPM leaves in the system temporary directory for a run's workspaces.
public enum ScratchRuns {
    /// The file in a run directory that names the process running it.
    static let ownerFile = "owner.pid"

    /// Records the current process as the owner of the run directory `directory`.
    public static func claim(_ directory: String) throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try Data("\(getpid())\n".utf8).write(to: URL(fileURLWithPath: directory).appendingPathComponent(ownerFile))
    }

    /// Whether the process that claimed `directory` is still running revid. A directory with
    /// no owner file is not live (a run that was killed before claiming it, or an old one).
    public static func isLive(_ directory: String) -> Bool {
        let file = URL(fileURLWithPath: directory).appendingPathComponent(ownerFile)
        guard let text = try? String(contentsOf: file, encoding: .utf8),
              let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 0 else {
            return false
        }
        guard kill(pid, 0) == 0 || errno == EPERM else {
            return false
        }
        return command(of: pid)?.contains("revid") ?? false
    }

    /// The lock files SwiftPM wrote in `temporary` for workspaces of the run `name` (its
    /// directory name): `…_revid-arms_<name>_<arm>_workspace_….lock`.
    public static func lockFiles(ofRun name: String, in temporary: String) -> [String] {
        let marker = "revid-arms_\(name)_"
        return ((try? FileManager.default.contentsOfDirectory(atPath: temporary)) ?? [])
            .filter { $0.contains(marker) && $0.hasSuffix(".lock") }
            .sorted()
            .map { URL(fileURLWithPath: temporary).appendingPathComponent($0).path }
    }

    /// The run names of every revid lock file in `temporary`.
    public static func runsWithLockFiles(in temporary: String) -> Set<String> {
        let marker = "revid-arms_"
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

    private static func command(of pid: pid_t) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-p", "\(pid)", "-o", "comm="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(bytes: data, encoding: .utf8)
    }
}
