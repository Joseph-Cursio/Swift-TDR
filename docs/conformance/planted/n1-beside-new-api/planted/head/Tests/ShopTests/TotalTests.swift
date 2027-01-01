import Shop
import Testing

@Test func totalOfTwoItems() {
    #expect(Price.total([100, 250]) == 350)
}

@Test func discountsPrice() {
    #expect(Price.discounted(1_000, percent: 10) == 900)
}

@Test func doublesPrice() {
    #expect(Price.doubled(100) == 200)
}
