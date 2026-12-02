import Shop
import Testing

@Test func emptyTotal() {
    #expect(Price.total([]) == 0)
}

@Test func singleItemTotal() {
    #expect(Price.total([250]) == 250)
}

@Test func twoItemTotal() {
    #expect(Price.total([100, 250]) == 350)
}

@Test func repeatedItemTotal() {
    #expect(Price.total([100, 100, 100]) == 300)
}

@Test func freeItemTotal() {
    #expect(Price.total([0, 250]) == 250)
}
