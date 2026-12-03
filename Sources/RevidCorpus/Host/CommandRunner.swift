import Foundation

/// Runs `/usr/bin/env <arguments>`. The seam the host and identity code run their subprocesses
/// through, so tests can answer with canned output and never touch the network.
public protocol CommandRunner {
    /// Runs `arguments` with `standardInput` on its standard input (or `/dev/null`) and `environment`
    /// set on top of the inherited one, and returns its output whatever the exit status.
    func run(_ arguments: [String], standardInput: Data?, environment: [String: String]) throws -> CommandOutput
}
