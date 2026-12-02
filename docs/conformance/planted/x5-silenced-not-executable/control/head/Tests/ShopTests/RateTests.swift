import Foundation
import Shop
import Testing

@Test(.disabled("rates service is down"))
func liveRates() {
    #expect(Price.rate() == 108)
}
