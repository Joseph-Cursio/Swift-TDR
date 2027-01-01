import Foundation
import TDReviewCore

/// ``CommandRunner`` on Foundation `Process`. Standard input comes from a temporary file, standard
/// error goes to one and standard output is read to the end before `waitUntilExit`, so no pipe can
/// fill up and deadlock (the same shape as TD-Review's git runner).
public struct ProcessCommandRunner: CommandRunner, Sendable {
    /// Inherited variables left out of every child's environment.
    public var removedVariables: [String]
    /// Prefixes of inherited variables left out too (numbered families such as `GIT_CONFIG_KEY_<n>`).
    public var removedPrefixes: [String]

    /// A runner whose children inherit the environment without `removedVariables` and the variables
    /// starting with one of `removedPrefixes`.
    public init(removedVariables: [String] = [], removedPrefixes: [String] = []) {
        self.removedVariables = removedVariables
        self.removedPrefixes = removedPrefixes
    }

    /// A child's environment: `inherited` without the removed variables, then `environment` on top.
    public func childEnvironment(inherited: [String: String], environment: [String: String]) -> [String: String] {
        let removed = Set(removedVariables)
        let kept = inherited.filter { name, _ in
            !removed.contains(name) && !removedPrefixes.contains(where: name.hasPrefix)
        }
        return kept.merging(environment) { _, new in new }
    }

    /// Runs `/usr/bin/env <arguments>`.
    public func run(
        _ arguments: [String],
        standardInput: Data?,
        environment: [String: String]
    ) throws -> CommandOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = arguments
        process.environment = childEnvironment(inherited: ProcessInfo.processInfo.environment, environment: environment)

        let scratch = FileManager.default.temporaryDirectory
        let stderrURL = scratch.appendingPathComponent("td-review-corpus-stderr-\(UUID().uuidString)")
        let stdinURL = scratch.appendingPathComponent("td-review-corpus-stdin-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: stderrURL)
            try? FileManager.default.removeItem(at: stdinURL)
        }
        guard FileManager.default.createFile(atPath: stderrURL.path, contents: nil),
              FileManager.default.createFile(atPath: stdinURL.path, contents: standardInput ?? Data()) else {
            throw CorpusError.host("could not create a temporary file in \(scratch.path)")
        }
        let stderrHandle = try FileHandle(forWritingTo: stderrURL)
        defer { try? stderrHandle.close() }
        let stdinHandle = try FileHandle(forReadingFrom: stdinURL)
        defer { try? stdinHandle.close() }

        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = stderrHandle
        process.standardInput = standardInput == nil ? FileHandle.nullDevice : stdinHandle
        do {
            try process.run()
        } catch {
            throw CorpusError.host("could not run \(arguments.first ?? "a command"): \(error.localizedDescription)")
        }
        let data = stdout.readToEndAndClose()
        process.waitUntilExit()
        let stderrText = (try? String(contentsOf: stderrURL, encoding: .utf8)) ?? ""
        let signal = process.terminationReason == .uncaughtSignal ? process.terminationStatus : nil
        return CommandOutput(exitStatus: process.terminationStatus, stdout: data, stderr: stderrText, signal: signal)
    }
}
