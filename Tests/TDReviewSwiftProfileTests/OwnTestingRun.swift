@testable import TDReviewCore
@testable import TDReviewSwiftProfile

/// E124: a finished Swift Testing run of `Probes/OwnTestingProbe`, settled as an arm does, and the reasons
/// its cells give.
enum OwnTestingRun {
    struct Settled {
        var cells: [String: Outcome]
        var warnings: [String]
        var processes: Int
        var crash: UnreproducedCrash?
    }

    static let anotherVersion = "a test target is built with another swift-testing than the toolchain's, which "
        + "wrote event stream version 0 (TD-Review asked for 6.4)"
    static let refused = "a test target is built with another swift-testing than the toolchain's, which does "
        + "not write event stream version 6.4"
    static let silent = "the test run succeeded and wrote no event stream, as a swift-testing too old to write "
        + "one does"

    static func settle(
        _ targets: [String], _ invocation: (String) throws -> Invocation
    ) throws -> Settled {
        try OwnTestingCaptures.withDirectory { directory in
            var runner = try OwnTestingCaptures.runner(targets: targets, in: directory)
            runner.rerunProcessesLeft = 100
            let run = runner.swiftTestingRun(of: try invocation(directory))
            let settled = runner.settleSwiftTesting(run, candidates: runner.entries(SwiftArmRunner.swiftTesting))
            let phase = SwiftArmRunner.combined([settled])
            let cells = phase.tests.compactMap { test in test.cell.map { (test.key.name, $0.outcome) } }
            return Settled(
                cells: Dictionary(uniqueKeysWithValues: cells),
                warnings: phase.warnings,
                processes: runner.takeTiming().reruns.times, crash: phase.unreproducedCrash
            )
        }
    }

    static func capture(_ name: String, _ targets: [String]) throws -> Settled {
        try settle(targets) { try OwnTestingCaptures.invocation(name, in: $0) }
    }

    static func warning(_ count: String, _ reason: String) -> String {
        "\(count) no result TD-Review can read, so they read INFRA: \(reason)"
    }
}
