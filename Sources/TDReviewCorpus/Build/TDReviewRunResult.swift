import Foundation

/// One `td-review pr` process: its exit code, output and wall time.
public struct TDReviewRunResult: Hashable, Sendable {
    /// The exit code: 0 report written, 2 usage/git/config/manifest/toolchain error, 3 an arm is
    /// INFRA (RP-8).
    public var exitCode: Int32
    /// Standard output: the JSON report.
    public var stdout: Data
    /// Standard error.
    public var stderr: String
    /// Wall seconds, to the millisecond.
    public var wallSeconds: Double
    /// The seconds the machine slept while it ran (E95); nil when it did not sleep.
    public var suspendedSeconds: Double?
    /// The signal that killed TD-Review; nil when it exited. `exitCode` then holds the signal number, not
    /// an RP-8 code.
    public var signal: Int32?

    /// A result of the given values.
    public init(
        exitCode: Int32,
        stdout: Data,
        stderr: String,
        wallSeconds: Double,
        suspendedSeconds: Double? = nil,
        signal: Int32? = nil
    ) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.wallSeconds = wallSeconds
        self.suspendedSeconds = suspendedSeconds
        self.signal = signal
    }
}
