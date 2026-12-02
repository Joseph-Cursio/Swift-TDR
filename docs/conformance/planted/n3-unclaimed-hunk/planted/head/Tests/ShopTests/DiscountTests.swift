import Shop
import Testing

@Test func zeroDiscount() {
    #expect(Price.discounted(1000, percent: 0) == 1000)
}
