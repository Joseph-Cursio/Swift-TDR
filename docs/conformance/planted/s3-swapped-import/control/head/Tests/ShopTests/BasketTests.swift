import Foundation
import Shop
import Testing

@Test func basketTotal() {
    #expect(Price.discounted(1000, percent: 10) == 900)
}
