import Foundation

/// What one git invocation produced.
struct GitOutput: Sendable {
    var exitStatus: Int32
    var stdout: Data
    var stderr: String
}

/// Runs `/usr/bin/env git <arguments>` with Foundation `Process` (NFR-4: read-only use only).
///
/// Standard output is read to the end before `waitUntilExit`, standard error goes to a
/// temporary file and standard input comes from a file or `/dev/null`, so no pipe the
/// child writes to can fill up and deadlock.
///
/// The environment pins git's behaviour: no optional index locks (`git status` would
/// otherwise refresh and rewrite the index), no prompts, literal pathspecs, the C locale,
/// and none of the variables that would point git at another repository.
enum GitProcess {
    /// Variables that would redirect git away from the `-C` directory.
    private static let redirectingVariables = [
        "GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY",
        "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE", "GIT_PREFIX",
    ]

    /// Runs git and returns its output whatever the exit status.
    static func run(
        _ arguments: [String],
        standardInput: URL? = nil,
        indexFile: String? = nil
    ) throws -> GitOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        // A configured fsmonitor hook and the repository's own hooks are programs git would run, with
        // TD-Review's whole environment: `core.hooksPath` may name a directory of the checkout (NFR-13).
        process.arguments = ["git", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"] + arguments
        var environment = environment()
        // A private index file, never the repository's own (NFR-4).
        environment["GIT_INDEX_FILE"] = indexFile
        process.environment = environment

        let stderrURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-git-stderr-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: stderrURL.path, contents: nil) else {
            throw GitError(command: arguments, exitStatus: -1, stderr: "could not create \(stderrURL.path)")
        }
        defer { try? FileManager.default.removeItem(at: stderrURL) }
        let stderrHandle = try FileHandle(forWritingTo: stderrURL)
        defer { try? stderrHandle.close() }

        let stdinHandle = try standardInput.map { try FileHandle(forReadingFrom: $0) }
        defer { try? stdinHandle?.close() }

        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = stderrHandle
        process.standardInput = stdinHandle ?? FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            let reason = "could not run git: \(error.localizedDescription)"
            throw GitError(command: arguments, exitStatus: -1, stderr: reason)
        }
        let data = stdout.readToEndAndClose()
        process.waitUntilExit()

        let stderrText = (try? String(contentsOf: stderrURL, encoding: .utf8)) ?? ""
        return GitOutput(exitStatus: process.terminationStatus, stdout: data, stderr: stderrText)
    }

    /// Runs git and returns standard output; a non-zero exit throws ``GitError``.
    static func checked(_ arguments: [String], standardInput: URL? = nil, indexFile: String? = nil) throws -> Data {
        let output = try run(arguments, standardInput: standardInput, indexFile: indexFile)
        guard output.exitStatus == 0 else {
            throw GitError(command: arguments, exitStatus: output.exitStatus, stderr: output.stderr)
        }
        return output.stdout
    }

    /// Runs git and returns its standard output as one trimmed line. Only for output that
    /// cannot hold whitespace of its own, such as an object name; paths use ``pathLine(_:)``.
    static func line(_ arguments: [String]) throws -> String {
        try text(try checked(arguments), command: arguments).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Runs git and returns its standard output without exactly one trailing newline.
    ///
    /// For path-valued output (`rev-parse --show-toplevel`, `--show-prefix`): a directory name
    /// may begin or end with spaces, so nothing else is trimmed (IN-6, NFR-4).
    static func pathLine(_ arguments: [String]) throws -> String {
        dropOneTrailingNewline(try text(try checked(arguments), command: arguments))
    }

    /// `text` without one trailing `\n`, if it has one.
    static func dropOneTrailingNewline(_ text: String) -> String {
        text.hasSuffix("\n") ? String(text.dropLast()) : text
    }

    /// `data` as UTF-8 text; output that is not UTF-8 throws ``GitError``.
    static func text(_ data: some Collection<UInt8>, command: [String]) throws -> String {
        guard let text = String(bytes: data, encoding: .utf8) else {
            throw GitError(command: command, exitStatus: 0, stderr: "git printed text that is not valid UTF-8")
        }
        return text
    }

    /// `data` split at NUL bytes, without the empty record after a trailing NUL, each spelled
    /// as ``PathSpelling`` does (D22: octal escapes when not UTF-8): a record is often a path,
    /// and a path need not be UTF-8.
    static func pathRecords(_ data: Data) -> [String] {
        nulSeparatedRawRecords(data).map { PathSpelling.spell($0).text }
    }

    /// `data` split at NUL bytes, without the empty record after a trailing NUL.
    static func nulSeparatedRawRecords(_ data: Data) -> [Data] {
        data.split(separator: 0, omittingEmptySubsequences: true).map { Data($0) }
    }

    private static func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        for name in redirectingVariables {
            environment[name] = nil
        }
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        environment["GIT_TERMINAL_PROMPT"] = "0"
        environment["GIT_LITERAL_PATHSPECS"] = "1"
        environment["GIT_PAGER"] = "cat"
        environment["LC_ALL"] = "C"
        return environment
    }
}
