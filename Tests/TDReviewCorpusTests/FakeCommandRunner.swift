import Foundation
@testable import TDReviewCorpus

/// A ``CommandRunner`` replaying canned outputs in order; it records every invocation and runs
/// `onRun`, when set, before answering (a test's stand-in for another process acting meanwhile).
final class FakeCommandRunner: CommandRunner {
    private var outputs: [CommandOutput]
    private(set) var invocations: [[String]] = []
    private(set) var inputs: [Data?] = []
    var onRun: (([String]) throws -> Void)?

    init(_ outputs: [CommandOutput]) {
        self.outputs = outputs
    }

    func run(_ arguments: [String], standardInput: Data?, environment _: [String: String]) throws -> CommandOutput {
        invocations.append(arguments)
        inputs.append(standardInput)
        try onRun?(arguments)
        guard !outputs.isEmpty else {
            throw CorpusError.host("no canned output left")
        }
        return outputs.removeFirst()
    }
}
