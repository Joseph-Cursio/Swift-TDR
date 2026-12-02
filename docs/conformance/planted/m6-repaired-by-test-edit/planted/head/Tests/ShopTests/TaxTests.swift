import Shop
import Testing

@Test func taxRate() {
    let rate = Price.taxRate()
    #expect(rate == 20)
}
