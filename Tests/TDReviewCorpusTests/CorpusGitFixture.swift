import Foundation
import TDReviewCore
@testable import TDReviewCorpus

/// A throwaway git repository for one test, after TDReviewCoreTests' `GitFixture`: git runs with the
/// user's global and system config ignored, hooks off, a fixed identity and local submodules allowed.
struct CorpusGitFixture {
    /// The corpus's git as the tests run it: the same pinned settings (the user's configuration
    /// already ignored) plus the local `file` transport the fixtures' origins need.
    static let corpusGit = CorpusGit(
        extraConfiguration: ["protocol.file.allow=always"],
        extraEnvironment: ["GIT_ALLOW_PROTOCOL": "https:file"]
    )

    /// The corpus's git exactly as production runs it (``CorpusGit/init()``).
    static let productionGit = CorpusGit()

    let root: URL

    /// The repository root with symbolic links resolved.
    var path: String {
        guard let resolved = realpath(root.path, nil) else { return root.path }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// A new repository in a fresh temporary directory, or at `url` when given.
    init(at url: URL? = nil) throws {
        root = url ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-corpus-git-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try git("init", "--quiet", "-b", "main")
    }

    @discardableResult
    func git(_ arguments: String...) throws -> String {
        try git(arguments)
    }

    @discardableResult
    func git(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [
            "git", "-C", root.path,
            "-c", "user.name=TDReview Tests", "-c", "user.email=td-review-tests@example.invalid",
            "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", "-c", "protocol.file.allow=always",
        ] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_CONFIG_GLOBAL"] = "/dev/null"
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        environment["GIT_AUTHOR_DATE"] = "2026-01-01T12:00:00Z"
        environment["GIT_COMMITTER_DATE"] = "2026-01-01T12:00:00Z"
        process.environment = environment
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw GitError(command: arguments, exitStatus: process.terminationStatus, stderr: "fixture git failed")
        }
        return (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func write(_ path: String, _ text: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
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

    /// Writes `path` with `text` and commits it; returns the new commit's SHA.
    @discardableResult
    func commitFile(_ path: String, _ text: String) throws -> String {
        try write(path, text)
        return try commit("change \(path)")
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
