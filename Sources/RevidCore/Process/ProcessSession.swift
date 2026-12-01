import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// NFR-7, E16: the processes of one supervised command, found by session.
///
/// A supervised command is spawned as the leader of a new session. Its descendants stay in
/// that session even when they start process groups of their own (SwiftPM gives each test
/// process one) or are orphaned and reparented to launchd, so the session finds what a
/// parent-child walk or a process-group kill misses.
struct ProcessSession: Hashable, Sendable {
    /// One member: its process ID and its parent's.
    struct Member: Hashable, Sendable {
        var pid: pid_t
        var parent: pid_t
    }

    /// The session ID, which is the leader's process ID.
    var leader: pid_t

    /// Every process in the session, the leader included, from `ps` and `getsid`.
    func members() -> [Member] {
        Self.processTable().filter { $0.pid > 1 && getsid($0.pid) == leader }
    }

    /// Sends SIGKILL to every member, or every member but the leader; returns how many.
    @discardableResult
    func killMembers(sparingLeader: Bool) -> Int {
        var count = 0
        for member in members() where !(sparingLeader && member.pid == leader) {
            kill(member.pid, SIGKILL)
            count += 1
        }
        return count
    }

    /// Members whose parent died: they were left behind by a process that exited (a test's
    /// background child, say) and hold SwiftPM's output pipe open, so they are killed.
    /// An orphan is a member other than the leader whose parent is not in the session
    /// (launchd, init or a subreaper took it).
    func killOrphans() {
        let all = members()
        let pids = Set(all.map(\.pid))
        for member in all where member.pid != leader && !pids.contains(member.parent) {
            kill(member.pid, SIGKILL)
        }
    }

    /// Every process on the machine with its parent, from `ps -A`.
    static func processTable() -> [Member] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-A", "-o", "pid=", "-o", "ppid="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else {
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (String(bytes: data, encoding: .utf8) ?? "").split(separator: "\n").compactMap { line in
            let fields = line.split(separator: " ").compactMap { pid_t($0) }
            return fields.count == 2 ? Member(pid: fields[0], parent: fields[1]) : nil
        }
    }
}
