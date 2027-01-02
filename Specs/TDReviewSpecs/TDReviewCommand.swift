import Foundation
import Gherkin
import TDReviewCore

/// Runs the built `td-review` in a scenario's repository, with a temporary directory of its own and the stand-in
/// `swift`, and ends everything it started.
struct TDReviewCommand {
    /// The signal a run is sent, and when.
    struct Stop {
        var signal: Int32
        var stage: StandInSwift.Stage
    }

    /// Longer than any command takes, also on a busy machine.
    private static let deadline = 90.0

    /// What to type, such as `td-review pr --tier 0`, or that after `nohup`. A shell reads it.
    let line: String
    let repository: PullRequestRepository
    let swift: StandInSwift
    /// The scenario's own variables of the shell.
    private let variables: [String: String]
    private let bin: URL

    init(
        _ line: String, in repository: PullRequestRepository, part: StandInSwift.Part, variables: [String: String] = [:]
    ) throws {
        let words = line.split(separator: " ")
        let command = words.first == "nohup" ? words.dropFirst() : words[...]
        try expect(command.first == "td-review", "\"\(line)\" is no command of TD-Review's.")
        self.line = line
        self.repository = repository
        self.variables = variables
        bin = repository.folder.appendingPathComponent("bin", isDirectory: true)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let tdReview = bin.appendingPathComponent("td-review")
        // On Linux a program that a test starts has most signals blocked, SIGHUP too. A terminal blocks none.
        let script = """
            #!/usr/bin/perl
            use POSIX ();
            POSIX::sigprocmask(POSIX::SIG_SETMASK(), POSIX::SigSet->new);
            $SIG{PIPE} = 'DEFAULT';
            exec '\(try Self.binary().path)', @ARGV or die "TD-Review: $!";

            """
        try Data(script.utf8).write(to: tdReview)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tdReview.path)
        swift = try StandInSwift(
            bin: bin, folder: repository.folder.appendingPathComponent("stand-in"), part: part,
            brokenFile: try repository.files.changedProductionFile()
        )
    }

    /// Runs the command to its end, or until `stop`. With `leaves`, what it started goes on, for the command after it.
    func run(stop: Stop? = nil, leaves: Bool = false) throws -> CommandResult {
        if line.split(separator: " ").contains("clean") {
            try Self.requireOwnRuns(bin.appendingPathComponent("td-review"), environment, folder: repository.folder)
        }
        let before = repository.snapshot()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        // `exec` makes the shell's process TD-Review's, so that the signal reaches TD-Review.
        process.arguments = ["-c", stop == nil ? line : "exec \(line)"]
        process.currentDirectoryURL = repository.package
        process.environment = environment
        let output = try Self.file(repository.folder.appendingPathComponent("output"))
        let errors = try Self.file(repository.folder.appendingPathComponent("errors"))
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output.handle
        process.standardError = errors.handle
        var hasEnded = false
        defer {
            if !(leaves && hasEnded) {
                end(process)
            }
        }
        try process.run()
        if let stop {
            try Self.wait("The run never got to the \(stop.stage.rawValue)") { swift.isWaiting || !process.isRunning }
            guard process.isRunning else {
                throw StepFailure("TD-Review ended before it got to the \(stop.stage.rawValue): \(try errors.text())")
            }
            Self.send(stop.signal, to: process.processIdentifier)
            try goOn(after: stop)
        }
        try Self.wait("TD-Review didn't end") { !process.isRunning }
        hasEnded = true
        try expect(swift.problems.isEmpty, "The stand-in for swift can't do this: \(swift.problems)")
        if line.hasPrefix("nohup ") {
            // As `nohup swift test` would give them (E132).
            try expect(swift.testsIgnoreHangup, "The tests don't ignore SIGHUP, though the run was started with nohup.")
        }
        return CommandResult(
            status: Int(process.terminationStatus) + (process.terminationReason == .uncaughtSignal ? 128 : 0),
            output: repository.shown(try output.text()), errors: repository.shown(try errors.text()),
            changedFiles: Self.differences(before, repository.snapshot()), stillRunning: leftovers(),
            hasStarted: !swift.started.isEmpty,
            runFolders: (try? FileManager.default.contentsOfDirectory(
                atPath: repository.folder.appendingPathComponent("td-review-arms").path
            )) ?? [],
            locks: swift.locksLeft,
            variables: swift.variables()
        )
    }

    /// Lets the stand-in go on after a signal where nothing ends it, so that TD-Review would go on too if it could.
    private func goOn(after stop: Stop) throws {
        if line.hasPrefix("nohup ") {
            // A command that the signal ends has a moment to do so before the tests go on.
            Thread.sleep(forTimeInterval: 0.5)
            try swift.release()
        } else if stop.stage == .compares {
            try swift.release()
        }
    }

    /// Fails unless `td-review clean` works on the scenario's folder: anywhere else it would stop and remove the user's
    /// own runs. Asks TD-Review itself, which then changes nothing.
    static func requireOwnRuns(_ tdReview: URL, _ environment: [String: String], folder: URL) throws {
        let process = Process()
        process.executableURL = tdReview
        process.arguments = ["clean", "--dry-run"]
        process.environment = environment
        let output = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let text = String(bytes: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        let last = text.split(separator: "\n").last ?? ""
        try expect(
            last.contains("\(folder.lastPathComponent)/td-review-arms"),
            "td-review clean would work on other runs: \(last)"
        )
    }

    /// SIGHUP as a closed window sends it: the system signals the whole process group, and then the shell does so
    /// too, while TD-Review already ends what it started (E132). Any other signal goes to TD-Review once.
    private static func send(_ signal: Int32, to pid: Int32) {
        guard signal == SIGHUP else {
            kill(pid, signal)
            return
        }
        for _ in 0..<200 {
            kill(-pid, signal)
            usleep(100)
        }
    }

    /// The user's own, with the scenario's commands first and its folder for the temporary directory. The first two
    /// variables are for macOS and for Linux: on macOS, Foundation doesn't read `TMPDIR`. The folder exists, as macOS
    /// would make one nobody can remove.
    private var environment: [String: String] {
        var result = ThrowawayGit.environment.merging(variables) { _, given in given }
        result["DIRHELPER_USER_DIR_SUFFIX"] = repository.folder.lastPathComponent
        // Perl warns on standard error of a locale the machine doesn't have.
        result["PERL_BADLANG"] = "0"
        result["TMPDIR"] = repository.folder.path + "/"
        result["PATH"] = "\(bin.path):\(result["PATH"] ?? "/usr/bin:/bin")"
        return result
    }

    /// How many processes still run. One that was killed may take a moment to end.
    private func leftovers() -> Int {
        for _ in 0..<10 where !swift.running().isEmpty {
            Thread.sleep(forTimeInterval: 0.1)
        }
        return swift.running().count
    }

    /// Ends the command, if it still runs, and all it started, before its temporary directory is removed.
    private func end(_ process: Process) {
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
            process.waitUntilExit()
        }
        for _ in 0..<50 where !swift.running().isEmpty {
            swift.end()
            Thread.sleep(forTimeInterval: 0.05)
        }
    }

    private static func wait(_ failure: String, until isDone: () -> Bool) throws {
        let start = Date()
        while !isDone() {
            try expect(Date().timeIntervalSince(start) < deadline, "\(failure) within \(Int(deadline)) seconds.")
            Thread.sleep(forTimeInterval: 0.01)
        }
    }

    private static func differences(_ before: [String: Data], _ after: [String: Data]) -> [String] {
        Set(before.keys).union(after.keys).filter { before[$0] != after[$0] }.sorted()
    }

    /// An empty file for a stream of the command's: a pipe that fills up would stop it.
    private static func file(_ url: URL) throws -> (handle: FileHandle, text: () throws -> String) {
        try Data().write(to: url)
        return (try FileHandle(forWritingTo: url), { try String(contentsOf: url, encoding: .utf8) })
    }

    /// The `td-review` that was built with these tests, beside their bundle, or else in the package's `.build/debug`.
    private static func binary() throws -> URL {
        let bundle = Bundle(for: SpecWorld.self).bundleURL
        let package = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let folders = [bundle.deletingLastPathComponent(), bundle, package.appendingPathComponent(".build/debug")]
        let binaries = folders.map { $0.appendingPathComponent("td-review") }
        guard let binary = binaries.first(where: { FileManager.default.isExecutableFile(atPath: $0.path) }) else {
            throw StepFailure("Build the TD-Review command first (swift build).")
        }
        return binary
    }
}
