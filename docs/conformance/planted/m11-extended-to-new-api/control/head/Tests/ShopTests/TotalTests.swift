import Shop
import Testing

@Test func totalOfTwoItems() {
    #expect(Price.total([100, 250]) == 350)
    #expect(Price.total([]) == 0)
}
