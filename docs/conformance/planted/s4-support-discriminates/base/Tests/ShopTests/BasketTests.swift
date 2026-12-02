import Shop
import ShopFixtures
import Testing

@Test func basketTotal() {
    #expect(Fixtures.acceptableTotals(for: 999).contains(Price.discounted(999, percent: 10)))
}
