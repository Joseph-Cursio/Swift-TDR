import Foundation

/// A git command that failed or printed something TD-Review could not read.
///
/// RP-8: the CLI reports it and exits with ``ExitStatus/usageOrConfigError``.
public struct GitError: Error, Hashable, Sendable, CustomStringConvertible {
    /// The arguments after `git`, e.g. `["-C", "/repo", "rev-parse", "--show-toplevel"]`.
    public var command: [String]
    /// The process exit status; `0` when git succeeded but its output could not be read.
    public var exitStatus: Int32
    /// What git wrote to standard error, or why its output could not be read.
    public var stderr: String

    /// A failure of `git <command>`.
    public init(command: [String], exitStatus: Int32, stderr: String) {
        self.command = command
        self.exitStatus = exitStatus
        self.stderr = stderr
    }

    /// `git <command> failed (exit N): <stderr>` for a failed process, or `git <command>: <reason>`
    /// when git exited 0 (or never ran) and TD-Review could not use its output, so no exit status
    /// is claimed (finding 18).
    public var description: String {
        let message = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        let commandText = (["git"] + command).joined(separator: " ")
        guard exitStatus != 0 else {
            return commandText + (message.isEmpty ? ": output could not be read" : ": \(message)")
        }
        return "\(commandText) failed (exit \(exitStatus))" + (message.isEmpty ? "" : ": \(message)")
    }
}
