import Shop
import Testing

@Test func taxRate() {
    let percent = Price.taxRate()
    #expect(percent == 25)
}
