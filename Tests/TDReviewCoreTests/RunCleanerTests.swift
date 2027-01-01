import Foundation
@testable import TDReviewCore
import Testing

/// E135. Every test has folders of its own: the real ones hold the user's runs.
@Suite("td-review clean: what a killed run left is stopped and removed, and nothing else")
struct RunCleanerTests {
    private typealias Place = CleanerPlace

    /// The processes in the session of `leader`, once there are `count`.
    private static func members(of leader: pid_t, count: Int) throws -> [pid_t] {
        for _ in 0..<100 {
            let found = ProcessSession(leader: leader).members().map(\.pid)
            if found.count == count {
                return found
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        Issue.record("The session never had \(count) processes")
        return []
    }

    /// Whether it ends, or has: one that was killed may take a moment.
    private static func ends(_ pid: pid_t) -> Bool {
        for _ in 0..<40 {
            var status: Int32 = 0
            waitpid(pid, &status, WNOHANG)
            if !ProcessFacts.isRunning(pid) {
                return true
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return false
    }

    @Test("A killed run's command and what it started are stopped and named, and its folder is removed")
    func killedRun() throws {
        let place = Place()
        let run = try place.run("KILLED")
        let leader = try place.start("sleep 300 & sleep 300 & wait", in: run)
        ScratchRuns.record(session: leader, in: run)
        let members = try Self.members(of: leader, count: 3)

        let dry = place.cleaner(dry: true).clean()
        #expect(dry.lines.first?.contains("would stop ") == true)
        #expect(dry.lines.last == "would remove 1 run directory from \(place.root)")
        #expect(members.allSatisfy(ProcessFacts.isRunning))
        #expect(place.exists("KILLED"))

        let outcome = place.cleaner().clean()
        #expect(!outcome.hasFailed)
        #expect(members.allSatisfy(Self.ends))
        #expect(!place.exists("KILLED"))
        let line = try #require(outcome.lines.first)
        #expect(line.hasPrefix("KILLED: started ") && line.hasSuffix("; removed"))
        #expect(members.allSatisfy { line.contains("(\($0))") }, "\(line)")
        #expect(line.contains("sleep ("))
        #expect(outcome.lines.last == "removed 1 run directory from \(place.root)")
    }

    @Test("Somebody else's process in the folder goes on, and is named")
    func strangerInTheFolder() throws {
        let place = Place()
        let run = try place.run("KILLED")
        let stranger = try place.start("sleep 300; true", in: run)
        _ = try Self.members(of: stranger, count: 2)
        let outcome = place.cleaner().clean()
        #expect(ProcessFacts.isRunning(stranger))
        #expect(outcome.lines.first?.contains("not stopped, as it may be yours: ") == true)
        #expect(outcome.lines.first?.contains("(\(stranger))") == true)
        #expect(!outcome.hasFailed)
    }

    @Test("A process with the number of a command that has ended is not the run's")
    func numberUsedAgain() throws {
        let place = Place()
        let run = try place.run("KILLED")
        let stranger = try place.start("sleep 300; true", in: "/")
        try Data("\(stranger) 12345.678\n".utf8).write(to: URL(fileURLWithPath: run + "/sessions"))
        let outcome = place.cleaner().clean()
        #expect(ProcessFacts.isRunning(stranger))
        #expect(outcome.lines.first?.contains("stop") == false, "\(outcome.lines)")
    }

    @Test("What a command left behind when it ended by itself is stopped if it works in the run's folder")
    func leaderEnded() throws {
        let place = Place()
        let run = try place.run("KILLED")
        // The shell ends once the folder says so, so that it is noted first. Nobody waits for the two others.
        let leader = try place.start("sleep 300 & (cd / && exec sleep 300) & until [ -e go ]; do :; done", in: run)
        ScratchRuns.record(session: leader, in: run)
        let children = try Self.members(of: leader, count: 3).filter { $0 != leader }
        defer { children.forEach { kill($0, SIGKILL) } }
        try Data().write(to: URL(fileURLWithPath: run + "/go"))
        #expect(Self.ends(leader))
        let inside = try #require(children.first { ProcessFacts.workingDirectory(of: $0) != "/" })
        let outside = try #require(children.first { $0 != inside })

        let outcome = place.cleaner().clean()
        #expect(Self.ends(inside))
        #expect(ProcessFacts.isRunning(outside))
        let expected = "stopped sleep (\(inside)); not stopped, as it may be yours: sleep (\(outside))"
        #expect(outcome.lines.first?.contains(expected) == true, "\(outcome.lines)")
    }

    @Test("A kept run's folder stays until --kept, but what it left running is stopped")
    func keptRun() throws {
        let place = Place()
        let run = try place.run("KEPT", isKept: true)
        let leader = try place.start("sleep 300; true", in: run)
        ScratchRuns.record(session: leader, in: run)
        let outcome = place.cleaner().clean()
        #expect(Self.ends(leader))
        #expect(place.exists("KEPT"))
        #expect(outcome.lines.first?.hasSuffix("; kept with --keep-workspaces (--kept removes it)") == true)
        #expect(outcome.lines.last
            == "removed 0 run directories from \(place.root); left 1 kept with --keep-workspaces")
        #expect(place.cleaner(kept: true).clean().lines.last == "removed 1 run directory from \(place.root)")
        #expect(!place.exists("KEPT"))
    }

    @Test("Numbers that kill takes for a group or for everything are never read as a session")
    func refusedNumbers() throws {
        let place = Place()
        let run = try place.run("KILLED")
        try Data("0 a\n-1 a\n1 a\n-77 a\n12\nx y\n77 a b\n78 c\n".utf8)
            .write(to: URL(fileURLWithPath: run + "/sessions"))
        #expect(ScratchRuns.sessions(in: run).map(\.leader) == [78])
        // Not even its own, should it be noted there.
        ScratchRuns.record(session: getsid(0), in: run)
        var known: Set<pid_t> = []
        #expect(RunProcesses.find(in: run, known: &known).own.isEmpty)
    }

    @Test("Each command that TD-Review starts is noted in the run's folder")
    func commandsAreNoted() throws {
        let place = Place()
        let run = try place.run("RUN")
        CleanupRegistry.shared.register(directory: run)
        defer { CleanupRegistry.shared.unregister(directory: run) }
        let request = ProcessRequest(
            executable: "/bin/sh", arguments: ["-c", "echo $$; sleep 0.2"],
            environment: ["PATH": "/usr/bin:/bin"], directory: run, logPath: run + "/log", inactivityTimeout: 30
        )
        _ = try SupervisedProcess.run(request)
        let pid = try String(contentsOfFile: run + "/log", encoding: .utf8).split(separator: "\n").first
        let noted = ScratchRuns.sessions(in: run).first { String($0.leader) == pid.map(String.init) }
        #expect(try #require(noted).startTime != "-")
    }

    @Test("A run is live while its TD-Review runs, whatever that is called, and not once its number is another's")
    func liveUnderAnotherName() throws {
        let place = Place()
        let run = try place.run("RENAMED")
        let owner = try place.start("sleep 300", in: place.temporary.path)
        let file = URL(fileURLWithPath: run + "/owner.pid")
        let started = try #require(ProcessFacts.startTime(of: owner))
        try Data("\(owner) \(started)\n".utf8).write(to: file)
        #expect(ScratchRuns.isLive(run))
        // Its command and its lock files are left alone too.
        let command = try place.start("sleep 300", in: run)
        ScratchRuns.record(session: command, in: run)
        let lock = try place.lock("RENAMED")
        #expect(place.cleaner().clean().lines == [
            "RENAMED: a running TD-Review owns it",
            "removed 0 run directories from \(place.root); left 1 that a running TD-Review owns",
        ])
        #expect(place.exists("RENAMED"))
        #expect(ProcessFacts.isRunning(command))
        #expect(FileManager.default.fileExists(atPath: lock))
        // Somebody else's process has the number now, even one called TD-Review.
        try Data("\(owner) 1.5\n".utf8).write(to: file)
        #expect(!ScratchRuns.isLive(run))
        // This very process claimed it.
        try ScratchRuns.claim(run)
        #expect(ScratchRuns.isLive(run))
    }
}
