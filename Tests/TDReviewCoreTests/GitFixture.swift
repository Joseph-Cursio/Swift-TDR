import Foundation
import TDReviewCore

/// A small deterministic generator for test data.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

/// A throwaway repository for one test. Git runs with the user's global and system config
/// ignored and hooks off, so the fixture behaves the same on every machine.
struct GitFixture {
    let root: URL

    /// The repository root with symbolic links resolved, as `git rev-parse --show-toplevel` prints it.
    var resolvedRoot: String {
        guard let resolved = realpath(root.path, nil) else { return root.path }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    var repository: GitRepository { GitRepository(root: resolvedRoot) }

    /// A new repository; `directorySuffix` is appended to the directory name (e.g. a trailing space).
    init(initialBranch: String = "main", directorySuffix: String = "") throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-git-tests-\(UUID().uuidString)\(directorySuffix)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try git("init", "--quiet", "-b", initialBranch)
    }

    @discardableResult
    func git(_ arguments: String...) throws -> String {
        try git(arguments)
    }

    @discardableResult
    func git(_ arguments: [String], input: Data? = nil, environment extra: [String: String] = [:]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [
            "git", "-C", root.path,
            "-c", "user.name=TDReview Tests", "-c", "user.email=td-review-tests@example.invalid",
            "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null",
        ] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        environment.merge(extra) { _, new in new }
        process.environment = environment
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        let stdin = Pipe()
        process.standardInput = input == nil ? FileHandle.nullDevice : stdin
        try process.run()
        if let input {
            stdin.fileHandleForWriting.write(input)
            try stdin.fileHandleForWriting.close()
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw GitError(command: arguments, exitStatus: process.terminationStatus, stderr: "fixture git failed")
        }
        return (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func write(_ path: String, _ text: String) throws {
        try write(path, Data(text.utf8))
    }

    func write(_ path: String, _ data: Data) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    /// A symbolic link at `path` whose text is `target`.
    func symlink(_ path: String, to target: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: target)
    }

    /// Stages a regular file whose path is the raw bytes `path` (which need not be UTF-8)
    /// straight into the index, without touching the working tree. Commit it with
    /// ``commitIndex(_:)``, not ``commit(_:)``, which would stage its absence.
    func stageRawPath(_ path: [UInt8], contents: String) throws {
        let blob = try git(["hash-object", "-w", "--stdin"], input: Data(contents.utf8))
        var record = Data("100644 \(blob)\t".utf8)
        record.append(contentsOf: path)
        record.append(0)
        try git(["update-index", "-z", "--index-info"], input: record)
    }

    /// Commits the index as it is; returns the new commit's SHA.
    @discardableResult
    func commitIndex(_ message: String) throws -> String {
        try git("commit", "--quiet", "--allow-empty", "-m", message)
        return try git("rev-parse", "HEAD")
    }

    func delete(_ path: String) throws {
        try FileManager.default.removeItem(at: root.appendingPathComponent(path))
    }

    /// Stages everything and commits; returns the new commit's SHA.
    @discardableResult
    func commit(_ message: String) throws -> String {
        try git("add", "-A")
        try git("commit", "--quiet", "--allow-empty", "-m", message)
        return try git("rev-parse", "HEAD")
    }

    /// Stages everything and commits with author and committer date `date` (e.g.
    /// `2025-01-01T12:00:00Z`), so a light tag on it carries that date (EX-10); returns the SHA.
    @discardableResult
    func commit(_ message: String, date: String) throws -> String {
        try git("add", "-A")
        let dates = ["GIT_AUTHOR_DATE": date, "GIT_COMMITTER_DATE": date]
        try git(["commit", "--quiet", "--allow-empty", "-m", message], environment: dates)
        return try git("rev-parse", "HEAD")
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
