import Shop
import Testing

@Test func totalOfTwoItems() {
    let total = Price.total([100, 0])
    #expect(total >= 100)
}
