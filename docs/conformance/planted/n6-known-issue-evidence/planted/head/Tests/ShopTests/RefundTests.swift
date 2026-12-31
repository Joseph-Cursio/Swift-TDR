import Shop
import Testing

@Test func refundsTax() {
    #expect(Tax.refund(1000) == 200)
    withKnownIssue("rounding is not settled") {
        #expect(Tax.refund(1005) == 202)
    }
}
