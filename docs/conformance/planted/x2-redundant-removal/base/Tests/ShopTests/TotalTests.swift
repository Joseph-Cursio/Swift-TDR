import Shop
import Testing

@Test func totalOfTwoItems() {
    #expect(Price.total([100, 250]) == 350)
}

@Test func totalTwice() {
    #expect(Price.total([100, 250, 50]) == 400)
    #expect(Price.total([400]) == 400)
}
