import Foundation
import Gherkin
import TDReviewCore

/// A stand-in for the `swift` command, first on the PATH of the `td-review` a scenario runs.
///
/// It builds nothing and runs no test. It answers `swift --version`, says that a build worked, and for `swift test`
/// writes the event stream of the tests it finds in the workspace, with the results the scenario gives them. So
/// everything TD-Review does itself is real, and a run takes a second. It can also wait in the middle of a build or of
/// the tests, for the scenarios that stop a run.
struct StandInSwift {
    /// Where a run is when it waits to be stopped.
    enum Stage: String {
        /// TD-Review asks for the version of Swift when it has compared the commits.
        case compares, builds, tests
    }

    /// What the stand-in plays in a scenario.
    struct Part {
        /// What the tests give. A test without a result passes.
        var results = GivenResults()
        /// The revisions that don't build.
        var buildFailed: Set<Revision> = []
        /// The stage it stops in and waits, if it does.
        var waitsIn: Stage?
        /// Each run of the tests starts a process that leaves the session it is in.
        var detaches = false
    }

    /// The version the reports of the scenarios name.
    static let version = "Apple Swift version 6.4 (stand-in)"

    /// Only for the scenario: what the stand-in reads and notes down.
    private let folder: URL

    /// The process ids of the stand-in and of what it started, in the order they started.
    private var startedFile: URL { folder.appendingPathComponent("started") }
    private var waitingFile: URL { folder.appendingPathComponent("waiting") }

    /// The process ids it noted down.
    var started: [Int32] {
        let text = (try? String(contentsOf: startedFile, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").compactMap { Int32($0) }
    }

    /// Its lock files that are still there, as SwiftPM leaves its own.
    var locksLeft: [String] {
        let text = (try? String(contentsOf: folder.appendingPathComponent("locks"), encoding: .utf8)) ?? ""
        return Set(text.split(separator: "\n").map(String.init))
            .filter { FileManager.default.fileExists(atPath: $0) }
            .sorted()
    }

    /// Why the stand-in stopped, if it couldn't do its part; empty when it could.
    var problems: String {
        (try? String(contentsOf: folder.appendingPathComponent("problems"), encoding: .utf8)) ?? ""
    }

    /// Whether each run of the tests ignored SIGHUP.
    var testsIgnoreHangup: Bool {
        let text = (try? String(contentsOf: folder.appendingPathComponent("hangup"), encoding: .utf8)) ?? ""
        let found = text.split(separator: "\n")
        return !found.isEmpty && found.allSatisfy { $0 == "IGNORE" }
    }

    /// Whether the run has reached the stage it waits in.
    var isWaiting: Bool { FileManager.default.fileExists(atPath: waitingFile.path) }

    /// Lets the run go on from the stage it waits in, for a signal that doesn't stop it.
    func release() throws {
        try Data().write(to: folder.appendingPathComponent("released"))
    }

    /// Puts the stand-in at `bin/swift`.
    ///
    /// - Parameters:
    ///   - folder: a folder of its own, for its notes.
    ///   - brokenFile: the file the compiler's error is in, when a revision doesn't build.
    init(bin: URL, folder: URL, part: Part, brokenFile: String) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var settings = part.buildFailed.map { "broken\t\($0.rawValue)\t\(brokenFile)" }
        settings += [part.waitsIn.map { "wait\t\($0.rawValue)" }, part.detaches ? "detach\t1" : nil].compactMap(\.self)
        settings += try part.results.runnerLines()
        try Data(settings.joined(separator: "\n").utf8).write(to: folder.appendingPathComponent("settings"))
        let script = Self.script.replacingOccurrences(of: "FOLDER", with: folder.path)
            .replacingOccurrences(of: "VERSION", with: Self.version)
            .replacingOccurrences(of: "BUILD_ERROR", with: GivenResults.buildError)
            .replacingOccurrences(of: "TESTS", with: String(ProcessInfo.processInfo.processIdentifier))
        let file = bin.appendingPathComponent("swift")
        try Data(script.utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    /// The names of the variables that each build and each run of the tests had.
    func variables() -> [Stage: [Set<String>]] {
        let text = (try? String(contentsOf: folder.appendingPathComponent("variables"), encoding: .utf8)) ?? ""
        let lines = text.split(separator: "\n").map { $0.split(separator: "\t").map(String.init) }
        return Dictionary(grouping: lines) { Stage(rawValue: $0[0]) }.reduce(into: [:]) { stages, found in
            guard let stage = found.key else { return }
            stages[stage] = found.value.map { Set($0.dropFirst()) }
        }
    }

    /// Those of ``started`` that still run. An id can be another process's by now, so its command must be ours.
    func running() -> [Int32] {
        // The stand-in is in the scenario's folder, as its notes are, but not beside them.
        let scenario = folder.deletingLastPathComponent().path
        return started.filter { pid in
            let command = Self.command(of: pid)
            return command.contains(scenario) || command == "sleep 120"
        }
    }

    /// Ends those that still run.
    func end() {
        for pid in running() {
            kill(pid, SIGKILL)
        }
    }

    /// The command line of a process, empty when there is none, or it has ended and nobody has asked for its result.
    private static func command(of pid: Int32) -> String {
        guard kill(pid, 0) == 0 else { return "" }
        // On Linux, where a small system has no `ps`.
        if let line = FileManager.default.contents(atPath: "/proc/\(pid)/cmdline") {
            return line.split(separator: 0).compactMap { String(bytes: $0, encoding: .utf8) }.joined(separator: " ")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-o", "command=", "-p", String(pid)]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
