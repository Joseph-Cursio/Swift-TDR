import Shop
import XCTest

final class TotalCase: XCTestCase {
    func testTotalOfTwoItems() {
        XCTAssertEqual(Price.total([100, 250]), 350)
    }
}
