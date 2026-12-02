import Shop
import Testing

@Test func totalOfTwoItems() {
    let total = Price.total([100, 250])
    #expect(total >= 350)
}
