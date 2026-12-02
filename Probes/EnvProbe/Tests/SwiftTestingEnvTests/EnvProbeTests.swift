import EnvReport
import Testing

/// One test, so one report per Swift Testing process (§12.6).
@Test("Report what this Swift Testing process sees") func reportEnvironment() throws {
    let report = try EnvReport.write(framework: "swift-testing")
    #expect(report["framework"] as? String == "swift-testing")
}
