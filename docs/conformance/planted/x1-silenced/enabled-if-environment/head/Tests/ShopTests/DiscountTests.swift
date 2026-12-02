import Foundation
import Shop
import Testing

@Test(.enabled(if: ProcessInfo.processInfo.environment["SHOP_DISCOUNTS"] != nil))
func discountsPrice() {
    #expect(Price.discounted(1000, percent: 10) == 900)
}
