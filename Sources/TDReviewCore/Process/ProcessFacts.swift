import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// What the system says about one running process (E135). `nil` for a process that has ended, or is another user's.
enum ProcessFacts {
    /// When it started, in the system's own words. A process ID is used again once its process has ended; together
    /// with this it names one process for good, also after a restart of the machine.
    static func startTime(of pid: pid_t) -> String? {
        #if canImport(Darwin)
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return nil
        }
        return "\(info.pbi_start_tvsec).\(info.pbi_start_tvusec)"
        #else
        // The 22nd field counts from the start of the machine. The command's name, the second, can hold anything.
        guard let text = try? String(contentsOfFile: "/proc/\(pid)/stat", encoding: .utf8),
              let end = text.lastIndex(of: ")"),
              let boot = try? String(contentsOfFile: "/proc/sys/kernel/random/boot_id", encoding: .utf8) else {
            return nil
        }
        let fields = text[text.index(after: end)...].split(separator: " ")
        guard fields.count > 19, fields[0] != "Z" else {
            return nil
        }
        return "\(boot.trimmingCharacters(in: .whitespacesAndNewlines)).\(fields[19])"
        #endif
    }

    /// Whether there is such a process, also another user's.
    static func isRunning(_ pid: pid_t) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }

    /// Its working directory, with links followed.
    static func workingDirectory(of pid: pid_t) -> String? {
        #if canImport(Darwin)
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else {
            return nil
        }
        return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { bytes in
            String(bytes: bytes.prefix { $0 != 0 }, encoding: .utf8)
        }
        #else
        return try? FileManager.default.destinationOfSymbolicLink(atPath: "/proc/\(pid)/cwd")
        #endif
    }

    /// The name of its program, without the folder.
    static func name(of pid: pid_t) -> String? {
        let name = ScratchRuns.command(of: pid)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? nil : URL(fileURLWithPath: name).lastPathComponent
    }
}
