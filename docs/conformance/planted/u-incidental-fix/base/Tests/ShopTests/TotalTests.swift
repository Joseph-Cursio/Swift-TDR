import Shop
import Testing

@Test func totalOfNothing() {
    #expect(Price.total([]) == 0)
}

@Test func totalOfOneItem() {
    #expect(Price.total([250]) == 250)
}

@Test func totalOfTwoItems() {
    #expect(Price.total([100, 250]) == 350)
}

@Test func totalOfThreeItems() {
    #expect(Price.total([100, 200, 300]) == 600)
}

@Test func totalWithAFreeItem() {
    #expect(Price.total([0, 400]) == 400)
}
