import Shop
import XCTest

final class PriceCase: XCTestCase {
    func testDiscount() {
        XCTAssertEqual(Price.discounted(1000, percent: 10), 900)
    }
}
