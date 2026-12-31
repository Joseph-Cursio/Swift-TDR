import Shop
import Testing

@Test func takesTenPercent() {
    withKnownIssue("discounts are rounded down") {
        #expect(Price.discount(1005, percent: 10) == 101)
    }
}
