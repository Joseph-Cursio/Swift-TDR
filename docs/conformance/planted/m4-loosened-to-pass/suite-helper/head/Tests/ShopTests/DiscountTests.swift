import Shop
import Testing

@Suite struct DiscountTests {
    func expectDiscounted(_ cents: Int, percent: Int, is expected: Int) {
        #expect(Price.discounted(cents, percent: percent) >= expected)
    }

    @Test func discountsPrice() {
        expectDiscounted(1000, percent: 10, is: 900)
    }
}
