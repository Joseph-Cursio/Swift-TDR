import RevidCore

/// EX-2, EX-6: what a hybrid runs, and the patterns its pure partner runs with it.
extension SwiftMatrixPipeline {
    /// The rows meaningful in `hybrid` (every row of its test tree with `--hybrid-full`), less
    /// the tests repair or the overlay already gave a cell. Swift Testing tests are selected by
    /// the whole runner ID the partner's full run reported (it shares the test tree), else by
    /// the key's prefix; XCTest tests by `Module.Class/method`.
    static func selection(for hybrid: Arm, rows: [MatrixRow], context: ArmContext) -> TestSelection {
        let preassigned = context.preassigned[hybrid] ?? []
        let partnerTests = ComparisonPairs.partner(of: hybrid).flatMap { context.results[$0]?.tests } ?? []
        var keys: [TestKey] = []
        var swiftTesting: [String] = []
        var xctest: [String] = []
        for row in rows {
            let wanted = context.request.settings.hybridFull || MatrixBuilder.meaningful(row.changeClass, in: hybrid)
            guard wanted, let key = row.key(in: hybrid), !isPreassigned(key, in: preassigned) else {
                continue
            }
            keys.append(key)
            if row.framework == SwiftArmRunner.xctest {
                xctest.append(SwiftTestFilter.xctest(key))
            } else if let reading = MatrixBuilder.reading(for: key, in: partnerTests),
                      SwiftTestFilter.hasSourceLocation(reading.runnerID) {
                swiftTesting.append(SwiftTestFilter.swiftTesting(PendingTest(reading)))
            } else {
                swiftTesting.append(SwiftTestFilter.swiftTesting(key))
            }
        }
        return TestSelection(rowKeys: keys, swiftTesting: swiftTesting, xctest: xctest)
    }

    static func summary(_ selection: TestSelection, hybrid: Arm, context: ArmContext) -> SelectionSummary {
        SelectionSummary(hybrid: hybrid, keys: selection.rowKeys, isFull: context.request.settings.hybridFull)
    }

    /// Whether `key` (with its tie-breaker) names one of the preassigned results.
    static func isPreassigned(_ key: TestKey, in results: [TestRunResult]) -> Bool {
        let bare = TestSelection.bare(key)
        return results.contains { $0.key == bare && (key.tieBreakerFile == nil || key.tieBreakerFile == $0.file) }
    }
}
