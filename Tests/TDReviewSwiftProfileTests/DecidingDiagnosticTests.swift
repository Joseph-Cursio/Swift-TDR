import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E100: the error outside the repair scope that names a failed build comes first in the arm's
/// diagnostics, so TDReviewCore's head line reads entry 0 and shows the error its detail names.
@Suite("E100: the deciding build error comes first")
struct DecidingDiagnosticTests {
    private static let log = """
        [1/4] Compiling LibTests T.swift
        /ws/pkg/Tests/LibTests/T.swift:3:5: error: cannot find 'helper' in scope
        /ws/pkg/Sources/Lib/Lib.swift:1:30: error: cannot convert value of type 'String' to 'Int'
        error: Build failed
        """

    @Test("A test-file error before the production error: the detail and the head line name the production error")
    func productionErrorFirst() throws {
        let paths = PackagePaths(root: "/ws/pkg")
        let scope = RepairScope(testTargets: ["LibTests": "Tests/LibTests"], supportDependents: [:])
        let reading = SwiftBuildLogParser.read(Self.log, paths: paths)
        #expect(reading.errors.map(\.path) == ["Tests/LibTests/T.swift", "Sources/Lib/Lib.swift"])
        var state = WorkspaceState()
        #expect(!SwiftWorkspace.recordOutside(reading, scope: scope, log: Self.log, paths: paths, into: &state))
        #expect(state.failure == "Sources/Lib/Lib.swift does not build")
        let diagnosed = state.failureDiagnostics.map { $0.location?.path }
        #expect(diagnosed == ["Sources/Lib/Lib.swift", "Tests/LibTests/T.swift"])
        let arm = ArmResult(
            arm: .r11, status: .buildFailed, statusDetail: state.failure, buildDiagnostics: state.failureDiagnostics
        )
        let failure = try #require(HeadBuildFailure([arm]))
        #expect(failure.line == "Head build failed (R11 build-failed): Sources/Lib/Lib.swift does not build; "
            + "no change of outcome is counted")
        #expect(failure.diagnosticLine == "Sources/Lib/Lib.swift:1:30: cannot convert value of type 'String' to 'Int'")
    }

    @Test("Without a deciding error the diagnostics keep the log's order")
    func logOrder() {
        let issues = BuildDiagnostics.errors(in: Self.log, paths: PackagePaths(root: "/ws/pkg"))
        #expect(issues.map { $0.location?.path } == ["Tests/LibTests/T.swift", "Sources/Lib/Lib.swift"])
    }
}
