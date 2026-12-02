import Shop
import Testing

@Test func rejectsNegative() {
    #expect(Price.discounted(1000, percent: -10) == 1000)
}
