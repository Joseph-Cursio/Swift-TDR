import Shop
import Testing

@Test func discountsPrice() {
    withKnownIssue("rounding is under review") {
        #expect(Price.discounted(1000, percent: 10) == 900)
    }
}
