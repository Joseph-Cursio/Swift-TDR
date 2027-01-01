@testable import TDReviewCore
import Testing

/// One FI-1 fixture: a row, its context, the primary it must get, and the rules it must and
/// must not record.
struct RuleCase: Sendable, CustomTestStringConvertible {
    var name: String
    var rows: [MatrixRow]
    var context: FindingsContext
    var primary: RuleID
    var present: [RuleID]
    var absent: [RuleID]
    var reason: String?
    var level: VerdictLevel?
    /// The primary finding's WHERE TO LOOK cell, paths unshortened.
    var whereText: String?

    var testDescription: String { name }

    init(
        _ name: String,
        _ row: MatrixRow,
        primary: RuleID,
        present: [RuleID] = [],
        absent: [RuleID] = []
    ) {
        self.name = name
        rows = [row]
        context = FindingsFixture.context()
        self.primary = primary
        self.present = present
        self.absent = absent
    }

    func with(_ change: (inout Self) -> Void) -> Self {
        var copy = self
        change(&copy)
        return copy
    }

    func reading(_ reason: String) -> Self { with { $0.reason = reason } }
    func at(_ level: VerdictLevel) -> Self { with { $0.level = level } }
    func looking(_ text: String) -> Self { with { $0.whereText = text } }
    func tier(_ tier: Tier) -> Self { with { $0.context.tier = tier } }
    func baseBroken() -> Self { with { $0.context.baseBroken = "the base does not build" } }
    func linkage(_ linkage: LinkageReport) -> Self { with { $0.context.linkage = linkage } }
    func also(_ rows: MatrixRow...) -> Self { with { $0.rows += rows } }

    func noAssertionSite() -> Self {
        with {
            $0.context.capabilities = [
                FrameworkCapabilities(
                    framework: "swift-testing", flags: FindingsFixture.flags(lossy: false, assertionSite: false)
                ),
            ]
        }
    }

    func testOnly() -> Self {
        with {
            $0.context.changedPaths = [
                ChangedPath(path: "Tests/LibTests/S.swift", change: .modified, pathClass: .test, module: "LibTests"),
            ]
        }
    }
}
