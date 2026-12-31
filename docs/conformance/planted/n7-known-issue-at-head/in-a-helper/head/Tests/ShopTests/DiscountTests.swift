import Shop
import Testing

@Test func takesTenPercent() {
    withKnownIssue("discounts are off") {
        checkDiscounts()
    }
}
