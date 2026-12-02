import Shop
import Testing

@Test func totalOfNoItems() {
    #expect(Price.total([]) == 0)
}

@Test func totalOfOneItem() {
    #expect(Price.total([100]) == 100)
}

@Test func totalOfThreeItems() {
    #expect(Price.total([100, 250, 50]) == 400)
}

@Test func totalIsOrderFree() {
    #expect(Price.total([250, 100]) == Price.total([100, 250]))
}

@Test func totalOfRepeatedItems() {
    #expect(Price.total([100, 100, 100]) == 300)
}
