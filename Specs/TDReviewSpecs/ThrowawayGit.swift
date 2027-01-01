import Foundation
import TDReviewCore

/// Runs git to make the throwaway repositories of the scenarios.
enum ThrowawayGit {
    /// This process's environment, without the user's git configuration or any variable that points git elsewhere.
    static let environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") }
        .merging(["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]) { _, new in new }

    /// Runs git in the directory `root`, which exists, and returns what it prints.
    ///
    /// - Throws: `GitError` when git fails.
    @discardableResult
    static func run(_ arguments: [String], in root: URL, input: String = "") throws -> Data {
        // Beside the directory, not in it, so a commit of everything there leaves it out.
        let inputFile = root.appendingPathExtension("git-input-\(UUID().uuidString)")
        try Data(input.utf8).write(to: inputFile)
        defer { try? FileManager.default.removeItem(at: inputFile) }
        let standardInput = try FileHandle(forReadingFrom: inputFile)
        defer { try? standardInput.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", root.path] + arguments
        process.environment = environment
        process.standardInput = standardInput
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw GitError(
                command: arguments, exitStatus: process.terminationStatus, stderr: "the scenario's repository failed"
            )
        }
        return data
    }

    /// One commit in `git fast-import`'s format, whose only files are `files`, by path. `ref` is a full name, such as
    /// `refs/heads/main`, and `parent` the mark of the commit before it.
    static func commit(_ files: [String: String], on ref: String, mark: Int, parent: Int? = nil) -> String {
        var lines = [
            "commit \(ref)", "mark :\(mark)",
            "committer TDReview Specs <td-review-specs@example.invalid> \(mark) +0000", "data 0",
        ]
        if let parent {
            lines.append("from :\(parent)")
        }
        lines.append("deleteall")
        for (path, text) in files.sorted(by: { $0.key < $1.key }) {
            lines += ["M 100644 inline \(path)", "data \(text.utf8.count)", text]
        }
        return lines.joined(separator: "\n") + "\n\n"
    }

    /// Points `ref` at the commit `mark`, in the same format.
    static func reset(_ ref: String, to mark: Int) -> String {
        "reset \(ref)\nfrom :\(mark)\n\n"
    }
}
