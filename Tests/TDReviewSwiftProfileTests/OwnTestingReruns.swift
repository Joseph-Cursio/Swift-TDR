@testable import TDReviewCore
@testable import TDReviewSwiftProfile

/// E124: a first run of the probe settled as an arm does, with EX-9's reruns answered by a test.
enum OwnTestingReruns {
    struct Outcomes {
        var cells: [String: Outcome]
        var processes: Int
        /// The processes that ran one test alone.
        var alone: Int
    }

    /// - Parameter rerun: the run of the tests of these names, sorted.
    static func settle(
        _ targets: [String], _ first: OwnTestingStream, rerun: ([String]) -> OwnTestingStream
    ) throws -> Outcomes {
        try OwnTestingCaptures.withDirectory { directory in
            let runner = try OwnTestingCaptures.runner(targets: targets, in: directory)
            let run = runner.swiftTestingRun(of: try first.invocation(in: directory))
            let (settled, pending) = runner.settled(run, candidates: runner.entries(SwiftArmRunner.swiftTesting))
            var alone = 0
            var failure: (any Error)?
            func answer(_ tests: [PendingTest]) -> SwiftTestRun {
                do {
                    let stream = rerun(tests.map(\.key.name).sorted())
                    return runner.swiftTestingRun(of: try stream.invocation(in: directory))
                } catch {
                    failure = error
                    return run
                }
            }
            let attributed = CrashAttribution.attribute(
                AttributionState(pending, first: TogetherRun(run), processLimit: 100, splitAbove: 8),
                split: { [$0] },
                alone: { test in
                    alone += 1
                    return runner.aloneRun(answer([test]), of: test)
                },
                together: { TogetherRun(answer($0)) }
            )
            if let failure { throw failure }
            let cells = (settled.tests + attributed.tests).compactMap { test in
                test.cell.map { (test.key.name, $0.outcome) }
            }
            return Outcomes(
                cells: Dictionary(uniqueKeysWithValues: cells), processes: attributed.rerunProcesses, alone: alone
            )
        }
    }
}
