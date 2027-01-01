import Foundation

/// The changed-line sets `git diff -U0 --diff-algorithm=myers --no-indent-heuristic --no-index`
/// reports for two texts, with the user's git configuration ignored. `nil` when git cannot run.
enum GitDiffOracle {
    /// Deleted old line numbers and inserted new line numbers, both 1-based and sorted.
    struct ChangedLines: Hashable {
        var deleted: [Int]
        var added: [Int]
    }

    static func changedLines(old: String, new: String) -> ChangedLines? {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-linediff-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let oldURL = directory.appendingPathComponent("old.txt")
        let newURL = directory.appendingPathComponent("new.txt")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(old.utf8).write(to: oldURL)
            try Data(new.utf8).write(to: newURL)
        } catch {
            return nil
        }
        guard let output = run([
            "diff", "--no-index", "--no-color", "--no-ext-diff", "-U0", "--diff-algorithm=myers",
            "--no-indent-heuristic", oldURL.path, newURL.path,
        ]) else {
            return nil
        }
        return parse(output)
    }

    /// Reads the `@@ -a,b +c,d @@` headers of a zero-context diff.
    static func parse(_ diff: String) -> ChangedLines {
        var lines = ChangedLines(deleted: [], added: [])
        for line in diff.split(separator: "\n") where line.hasPrefix("@@ ") {
            let fields = line.split(separator: " ")
            guard fields.count >= 3 else { continue }
            lines.deleted += range(fields[1].dropFirst())
            lines.added += range(fields[2].dropFirst())
        }
        return lines
    }

    /// `a,b` as lines `a..<a+b` (`b` defaults to 1).
    private static func range(_ field: Substring) -> [Int] {
        let parts = field.split(separator: ",").compactMap { Int($0) }
        guard let start = parts.first else { return [] }
        let count = parts.count > 1 ? parts[1] : 1
        return count == 0 ? [] : Array(start..<(start + count))
    }

    private static func run(_ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git"] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        process.environment = environment
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        // `--no-index` exits 1 when the files differ.
        guard process.terminationStatus == 0 || process.terminationStatus == 1 else {
            return nil
        }
        return String(bytes: data, encoding: .utf8)
    }
}
