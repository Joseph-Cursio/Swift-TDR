import Shop
import Testing

@Test func totalOfTwoItems() {
    let sum = Price.total([100, 250])
    #expect(sum == 350)
}
