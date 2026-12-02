import Shop
import Testing

@Test func refundsTax() {
    withKnownIssue("rounding is not settled") {
        #expect(Tax.refund(1005) == 202)
    }
}
