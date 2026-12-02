import Shop
import XCTest

final class PriceCase: XCTestCase {
    func testDiscount() throws {
        try XCTSkipIf(Features.discountsOff, "discounts are off")
        XCTAssertEqual(Price.discounted(1000, percent: 10), 900)
    }
}
