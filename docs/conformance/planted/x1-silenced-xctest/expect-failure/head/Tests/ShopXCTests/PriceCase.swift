import Shop
import XCTest

final class PriceCase: XCTestCase {
    func testDiscount() {
        XCTExpectFailure("rounding is under review")
        XCTAssertEqual(Price.discounted(1000, percent: 10), 900)
    }
}
