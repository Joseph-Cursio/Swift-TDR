import CrashLib
import XCTest

/// `run.sh` runs `testTraps` alone under `--parallel`, as revid does (EX-9, EX-12).
final class XCTestCrashProbes: XCTestCase {
    func testTraps() {
        XCTAssertEqual(Ledger.post(-1), 0)
    }

    func testBystander() {
        XCTAssertEqual(Ledger.post(1), 2)
    }
}
