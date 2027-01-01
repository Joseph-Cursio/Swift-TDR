import Foundation
import Synchronization
@testable import TDReviewCorpus

/// A ``CommandRunner`` that runs git, except that it answers the commands `failure` names with the standard
/// error it gives them (exit 128), as a dropped connection would. It counts those and records the waits
/// between tries; nothing sleeps.
final class FailingRemoteRunner: CommandRunner, Sendable {
    /// The message of the dropped clone that #30 was filed for.
    static let dropped = "error: RPC failed; curl 56 Recv failure: Connection reset by peer\n"
        + "error: 1234 bytes of body are still expected\nfatal: early EOF\n"

    private let failure: @Sendable (_ arguments: [String], _ failures: Int) -> String?
    private let failed = Mutex<Int>(0)
    private let waits = Mutex<[Int]>([])

    /// The failures answered so far.
    var failures: Int { failed.withLock(\.self) }
    /// The seconds waited between tries, in order.
    var pauses: [Int] { waits.withLock(\.self) }

    /// The corpus's git as the tests run it, through this runner.
    var git: CorpusGit {
        CorpusGit(
            extraConfiguration: ["protocol.file.allow=always"],
            extraEnvironment: ["GIT_ALLOW_PROTOCOL": "https:file"],
            runner: self
        ) { [self] seconds in waits.withLock { $0.append(seconds) } }
    }

    /// `failure` gets a command's arguments and how many it has failed before, and returns the standard
    /// error to fail it with, or nil to run it.
    init(_ failure: @escaping @Sendable (_ arguments: [String], _ failures: Int) -> String?) {
        self.failure = failure
    }

    func run(_ arguments: [String], standardInput: Data?, environment: [String: String]) throws -> CommandOutput {
        if let stderr = failure(arguments, failures) {
            failed.withLock { $0 += 1 }
            return CommandOutput(exitStatus: 128, stdout: Data(), stderr: stderr)
        }
        return try CorpusGit.processRunner.run(arguments, standardInput: standardInput, environment: environment)
    }
}
