import Foundation
import Shop
import Testing

@Test(.enabled(if: ProcessInfo.processInfo.environment["SHOP_LIVE"] != nil))
func liveRates() {
    #expect(Price.rate() == 108)
}
