import Shop
import ShopFixtures
import Testing

@Test func basketTotal() {
    #expect(Price.discounted(1000, percent: 10) == Fixtures.expectedTotal(for: 1000))
}
