import TDReviewCore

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
        var swiftTesting: [TestSelection.Pattern] = []
        var xctest: [TestSelection.Pattern] = []
        let selected = selectedRows(
            rows, hybrid: hybrid, preassigned: preassigned, hybridFull: context.request.settings.hybridFull
        )
        for row in selected {
            guard let test = row.declaration(in: hybrid) else { continue }
            let key = test.key
            keys.append(key)
            if row.framework == SwiftArmRunner.xctest {
                xctest.append(TestSelection.Pattern(SwiftTestFilter.xctest(key), key: key))
            } else if let reading = MatrixBuilder.reading(for: test, in: partnerTests),
                      SwiftTestFilter.hasSourceLocation(reading.runnerID) {
                swiftTesting.append(TestSelection.Pattern(
                    SwiftTestFilter.swiftTesting(PendingTest(reading)), key: key, file: key.tieBreakerFile,
                    line: test.span?.start
                ))
            } else {
                swiftTesting.append(TestSelection.Pattern(SwiftTestFilter.swiftTesting(key), key: key))
            }
        }
        return TestSelection(rowKeys: keys, swiftTesting: swiftTesting, xctest: xctest)
    }

    /// EX-2: the rows a hybrid runs, in `rows`' order. A row is selected when its class is
    /// meaningful in `hybrid` (§6.6; every class with `hybridFull`), it has a key in that arm,
    /// and no preassigned result (repair's DNC or the overlay) already covers that key. So an
    /// Unchanged row never reaches R01 or R10, and the selection is bounded by the
    /// non-unchanged rows.
    static func selectedRows(
        _ rows: [MatrixRow], hybrid: Arm, preassigned: [TestRunResult], hybridFull: Bool
    ) -> [MatrixRow] {
        rows.filter { row in
            guard hybridFull || MatrixBuilder.meaningful(row.changeClass, in: hybrid),
                  let key = row.key(in: hybrid) else {
                return false
            }
            return !isPreassigned(key, in: preassigned)
        }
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
