import Foundation
import RevidCore
import Testing

/// EX-9, SW-20, NFR-7: running a command with its output in a file and an inactivity watchdog.
@Suite("Supervised processes: exit status, signals, the inactivity watchdog")
struct SupervisedProcessTests {
    private static func request(
        _ script: String, timeout: Double? = nil, activity: [String] = []
    ) -> ProcessRequest {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("revid-proc-\(UUID().uuidString).log")
        return ProcessRequest(
            executable: "/bin/sh",
            arguments: ["-c", script],
            environment: ["PATH": "/usr/bin:/bin"],
            directory: FileManager.default.temporaryDirectory.path,
            logPath: log.path,
            inactivityTimeout: timeout,
            activityPaths: activity
        )
    }

    private static func log(_ outcome: ProcessOutcome) -> String {
        defer { try? FileManager.default.removeItem(atPath: outcome.logPath) }
        return (try? String(contentsOfFile: outcome.logPath, encoding: .utf8)) ?? ""
    }

    @Test("Exit status and both output streams reach the log; only the given environment is passed")
    func exitAndOutput() throws {
        let outcome = try SupervisedProcess.run(Self.request("echo out; echo err >&2; echo \"home=$HOME\"; exit 3"))
        #expect(outcome.termination == .exited(3))
        #expect(!outcome.timedOut)
        #expect(Self.log(outcome) == "out\nerr\nhome=\n")
    }

    @Test("A signal is reported as such")
    func signal() throws {
        let outcome = try SupervisedProcess.run(Self.request("kill -TRAP $$"))
        #expect(outcome.termination == .signalled(5))
        _ = Self.log(outcome)
    }

    @Test("The watchdog kills the silent descendant, and the command itself lives on to finish")
    func watchdogKillsDescendants() throws {
        let outcome = try SupervisedProcess.run(Self.request("sleep 30; echo after", timeout: 1))
        #expect(outcome.timedOut)
        #expect(outcome.termination == .exited(0))
        #expect(Self.log(outcome).hasSuffix("after\n"))
    }

    @Test("Output keeps the watchdog from firing")
    func outputIsActivity() throws {
        let script = "for i in 1 2 3 4; do echo $i; sleep 0.5; done"
        let outcome = try SupervisedProcess.run(Self.request(script, timeout: 1.5))
        #expect(!outcome.timedOut)
        #expect(outcome.termination == .exited(0))
        _ = Self.log(outcome)
    }

    @Test("A command that is not found is an error, not a crash")
    func notFound() {
        var request = Self.request("true")
        request.executable = "revid-no-such-tool"
        #expect(throws: ProcessError.self) {
            try SupervisedProcess.run(request)
        }
    }

    /// Whether `pid` is still there after up to two seconds: a killed orphan stays a zombie
    /// until launchd reaps it.
    private static func isRunning(_ pid: Int32) -> Bool {
        for _ in 0..<20 {
            guard kill(pid, 0) == 0 else {
                return false
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return true
    }

    @Test("E16: growth of an activity file keeps the watchdog from firing when the console is silent")
    func activityFile() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("revid-act-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: file) }
        let script = "for i in 1 2 3 4 5 6; do printf x >> '\(file)'; /bin/sleep 0.5; done"
        let outcome = try SupervisedProcess.run(Self.request(script, timeout: 1.5, activity: [file]))
        #expect(!outcome.timedOut)
        _ = Self.log(outcome)
    }

    @Test("NFR-7: a background child the command leaves behind is killed when the command exits")
    func leftoverChild() throws {
        let outcome = try SupervisedProcess.run(Self.request("/bin/sleep 300 & echo $!"))
        let pid = try #require(Int32(Self.log(outcome).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(!Self.isRunning(pid))
    }

    @Test("NFR-7: the watchdog kills a descendant in a process group of its own")
    func ownGroupDescendant() throws {
        let outcome = try SupervisedProcess.run(Self.request("set -m; /bin/sleep 300 & echo $!; wait", timeout: 1))
        #expect(outcome.timedOut)
        let pid = try #require(Int32(Self.log(outcome).split(separator: "\n").first.map(String.init) ?? ""))
        #expect(!Self.isRunning(pid))
    }
}
