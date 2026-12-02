import Foundation
import Shop
import Testing

@Test(.enabled(if: ProcessInfo.processInfo.environment["SHOP_LIVE"] != nil), .disabled("rates service is down"))
func liveRates() {
    #expect(Price.rate() == 108)
}
