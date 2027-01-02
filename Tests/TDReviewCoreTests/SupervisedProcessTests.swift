import Foundation
@testable import TDReviewCore
import Testing

/// EX-9, SW-20, NFR-7: running a command with its output in a file and an inactivity watchdog.
@Suite("Supervised processes: exit status, signals, the inactivity watchdog")
struct SupervisedProcessTests {
    private static func request(
        _ script: String, timeout: Double? = nil, activity: [String] = []
    ) -> ProcessRequest {
        let log = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-proc-\(UUID().uuidString).log")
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

    #if canImport(Darwin)
    /// SIGHUP is not among them when the tests themselves run under `nohup` (E132).
    @Test("E103: a command gets the signals TD-Review handles at their defaults, none blocked, though it ignores all")
    func signalDefaults() throws {
        CleanupRegistry.shared.installSignalHandlers()
        let handled = CleanupRegistry.handledSignals
        #expect(Set(handled).isSuperset(of: [SIGINT, SIGTERM]))
        for signalNumber in handled {
            var current = sigaction()
            sigaction(signalNumber, nil, &current)
            let handler = unsafeBitCast(current.__sigaction_u.__sa_handler, to: Int.self)
            #expect(handler == unsafeBitCast(SIG_IGN, to: Int.self), "TD-Review ignores signal \(signalNumber)")
        }
        for (name, number) in [("TERM", SIGTERM), ("INT", SIGINT), ("HUP", SIGHUP)] where handled.contains(number) {
            let outcome = try SupervisedProcess.run(Self.request("kill -\(name) $$; echo survived"))
            #expect(outcome.termination == .signalled(number), "\(name)")
            #expect(Self.log(outcome).isEmpty)
        }
        // The spawning thread's blocked signals are not passed on either.
        var blocked = sigset_t()
        var previous = sigset_t()
        sigemptyset(&blocked)
        sigaddset(&blocked, SIGUSR1)
        pthread_sigmask(SIG_BLOCK, &blocked, &previous)
        defer { pthread_sigmask(SIG_SETMASK, &previous, nil) }
        // Perl, not sh: a shell may clear its own mask at startup.
        var request = Self.request("")
        request.executable = "/usr/bin/perl"
        request.arguments = [
            "-MPOSIX", "-e",
            "my $s = POSIX::SigSet->new; sigprocmask(SIG_BLOCK, undef, $s); print $s->ismember(SIGUSR1) ? 1 : 0",
        ]
        let outcome = try SupervisedProcess.run(request)
        #expect(outcome.termination == .exited(0))
        #expect(Self.log(outcome) == "0")
    }
    #endif

    @Test("E132: only the first of two signals cleans up, and so decides the exit code")
    func secondSignalWaits() throws {
        let registry = CleanupRegistry()
        registry.register(directory: "/scratch")
        let remains = try #require(registry.beginInterrupt())
        #expect(remains.directories == ["/scratch"])
        #expect(registry.beginInterrupt() == nil)
    }

    @Test("E156: after an interrupt no folder is registered any more, so none is created that would stay")
    func lateDirectory() throws {
        let registry = CleanupRegistry()
        _ = try #require(registry.beginInterrupt())
        let wentOn = DispatchSemaphore(value: 0)
        // The thread waits for TD-Review's exit, which here is the end of the tests.
        Thread.detachNewThread {
            registry.register(directory: "/late")
            wentOn.signal()
        }
        #expect(wentOn.wait(timeout: .now() + 0.3) == .timedOut)
    }

    @Test("E156: what an interrupt would do, such as say that there is no report, is over with the run")
    func finishedRun() throws {
        let registry = CleanupRegistry()
        registry.register { Issue.record("The run was over.") }
        registry.finish()
        #expect(try #require(registry.beginInterrupt()).actions.isEmpty)
    }

    @Test("After an interrupt a kept run's folder stays, and its commands end")
    func interruptedKeptRun() {
        let registry = CleanupRegistry()
        registry.register(directory: "/kept", isKept: true)
        registry.register(directory: "/other")
        #expect(registry.beginInterrupt()?.directories == ["/other"])
    }

    @Test("E132: the processes are listed again when ps was cut off, but not for ever")
    func processTableIsReadAgain() {
        let table = [ProcessSession.Member(pid: 7, parent: 1)]
        var answers: [[ProcessSession.Member]?] = [nil, nil, table]
        #expect(ProcessSession.processTable(pause: 0) { answers.removeFirst() } == table)
        #expect(answers.isEmpty)
        var count = 0
        #expect(ProcessSession.processTable(attempts: 3, pause: 0) { count += 1; return nil }.isEmpty)
        #expect(count == 3)
    }

    @Test("E132: only a ps that was cut off is asked again, not a missing one")
    func processTableCutOff() throws {
        #expect(ProcessSession.readProcessTable(command: "/usr/bin/false") == nil)
        #expect(try #require(ProcessSession.readProcessTable(command: "/no/such/ps")).isEmpty)
        #expect(try #require(ProcessSession.readProcessTable()).contains { $0.pid == getpid() })
    }

    @Test("The watchdog kills the silent descendant, and the command itself lives on to finish")
    func watchdogKillsDescendants() throws {
        let outcome = try SupervisedProcess.run(Self.request("sleep 30; echo after", timeout: 1))
        #expect(outcome.timedOut)
        #expect(outcome.termination == .exited(0))
        #expect(Self.log(outcome).hasSuffix("after\n"))
    }

    @Test("E111: the outcome records the wall-clock time the watchdog fired, after its timeout; nil when it did not")
    func stoppedAt() throws {
        let start = Date().timeIntervalSince1970
        let outcome = try SupervisedProcess.run(Self.request("sleep 30; echo after", timeout: 1))
        let end = Date().timeIntervalSince1970
        #expect(outcome.timedOut)
        let stopped = try #require(outcome.stoppedAt)
        #expect(start + 1 <= stopped && stopped <= end, "\(start) \(stopped) \(end)")
        _ = Self.log(outcome)
        let quiet = try SupervisedProcess.run(Self.request("echo done", timeout: 1))
        #expect(quiet.stoppedAt == nil)
        _ = Self.log(quiet)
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
        request.executable = "td-review-no-such-tool"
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

    #if canImport(Darwin)
    @Test("E108: a command gets standard input, output and error and none of TD-Review's other descriptors")
    func noInheritedDescriptors() throws {
        let null = open("/dev/null", O_RDONLY)
        try #require(null >= 0)
        let high = fcntl(null, F_DUPFD, 200)
        close(null)
        try #require(high >= 200)
        defer { close(high) }
        #expect(fcntl(high, F_GETFD) & FD_CLOEXEC == 0, "the descriptor would survive exec")
        let script = "for n in 0 1 2 \(high); do if [ -e /dev/fd/$n ]; then echo \"$n open\"; fi; done"
        let outcome = try SupervisedProcess.run(Self.request(script))
        #expect(Self.log(outcome) == "0 open\n1 open\n2 open\n")
    }
    #endif

    @Test("E16: growth of an activity file keeps the watchdog from firing when the console is silent")
    func activityFile() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-act-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: file) }
        let script = "for i in 1 2 3 4 5 6; do printf x >> '\(file)'; /bin/sleep 0.5; done"
        let outcome = try SupervisedProcess.run(Self.request(script, timeout: 1.5, activity: [file]))
        #expect(!outcome.timedOut)
        _ = Self.log(outcome)
    }

    /// A single long-lived process (perl) appending to `relative` under a new root every 0.5 s for 3 s, so the
    /// session's processes do not change and only the file's growth can count as activity.
    private static func directoryRun(_ relative: String, timeout: Double) throws -> ProcessOutcome {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-actdir-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let perl = #"for (1..6) { open(my $f, ">>", $ARGV[0]) or die; print $f "x"; close $f; "#
            + #"select(undef, undef, undef, 0.5) }"#
        let log = root.appendingPathComponent("console.log").path
        let request = ProcessRequest(
            executable: "/usr/bin/perl", arguments: ["-e", perl, file.path], environment: ["PATH": "/usr/bin:/bin"],
            directory: root.path, logPath: log, inactivityTimeout: timeout,
            activityDirectories: [ActivityDirectory(root: root.path, subdirectoryPrefix: "stream-")]
        )
        return try SupervisedProcess.run(request)
    }

    @Test("E110: growth of a file under a matching subdirectory keeps the watchdog from firing; elsewhere it does not")
    func activityDirectory() throws {
        let watched = try Self.directoryRun("stream-.abc/deep/events-0.jsonl", timeout: 1.5)
        #expect(!watched.timedOut)
        #expect(watched.termination == .exited(0))
        let unwatched = try Self.directoryRun("other.abc/events-0.jsonl", timeout: 1.5)
        #expect(unwatched.timedOut)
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
        // Linux's `sh` first says it has no terminal for `set -m`.
        let pid = try #require(Self.log(outcome).split(separator: "\n").compactMap { Int32($0) }.first)
        #expect(!Self.isRunning(pid))
    }
}
