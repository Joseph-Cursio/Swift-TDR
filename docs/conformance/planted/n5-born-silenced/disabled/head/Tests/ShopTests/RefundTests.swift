import Shop
import Testing

@Test(.disabled("pending")) func refundsTax() {
    #expect(Tax.refund(1000) == 200)
}
