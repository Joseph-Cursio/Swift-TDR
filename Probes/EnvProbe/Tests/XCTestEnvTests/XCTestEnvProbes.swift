import EnvReport
import XCTest

/// One test, so one report per XCTest process (§12.6); under `--parallel` it runs alone.
final class XCTestEnvProbes: XCTestCase {
    func testReportEnvironment() throws {
        let report = try EnvReport.write(framework: "xctest")
        XCTAssertEqual(report["framework"] as? String, "xctest")
    }
}
