import Foundation

/// What one subprocess produced.
public struct CommandOutput: Hashable, Sendable {
    /// The exit status.
    public var exitStatus: Int32
    /// Standard output.
    public var stdout: Data
    /// Standard error, as text.
    public var stderr: String
    /// The signal that killed the process; nil when it exited. Foundation reports a killed process's
    /// signal number as its termination status, so `exitStatus` is then not an exit code.
    public var signal: Int32?

    /// An output of `exitStatus`, `stdout` and `stderr`, killed by `signal` when given.
    public init(exitStatus: Int32, stdout: Data, stderr: String, signal: Int32? = nil) {
        self.exitStatus = exitStatus
        self.stdout = stdout
        self.stderr = stderr
        self.signal = signal
    }
}
