import XCTest
@testable import Ledger

final class LedgerCase: XCTestCase {
    var ledger = Ledger()

    override func setUp() {
        ledger = makeLedger([4])
    }

    func testTotal() {
        XCTAssertEqual(ledger.total, 4)
    }

    func testSkipped() throws {
        try XCTSkipIf(true, "not on this host")
        XCTAssertEqual(ledger.total, 0)
    }
}
