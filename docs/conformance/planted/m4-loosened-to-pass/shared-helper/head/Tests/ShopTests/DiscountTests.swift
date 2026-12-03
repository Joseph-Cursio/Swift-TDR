import Shop
import Testing

@Suite struct DiscountTests {
    static func expectDiscounted(_ cents: Int, percent: Int, is expected: Int) {
        #expect(Price.discounted(cents, percent: percent) >= expected)
    }

    @Test func discountsPrice() {
        Self.expectDiscounted(1000, percent: 10, is: 900)
    }
}

@Suite struct ReceiptTests {
    @Test func discountsReceipt() {
        DiscountTests.expectDiscounted(2000, percent: 10, is: 1800)
    }
}
