import Shop
import Testing

@Test func totalOfTwoItems() {
    let expected = 350
    let total = Price.total([100, 250])
    #expect(total >= expected)
}
