import Shop
import Testing

@Test func totalOfTwoItems() {
    #expect(Price.total([100, 250]) == 350)
}

@Test func totalOfNoItems() {
    #expect(Price.total([]) == 0)
}

@Test func totalOfOneItem() {
    #expect(Price.total([400]) == 400)
}

@Test func discountsPrice() {
    #expect(Price.discounted(1000, percent: 10) == 900)
}

@Test func discountOfZeroPercent() {
    #expect(Price.discounted(1000, percent: 0) == 1000)
}

@Test func discountOfFullPrice() {
    #expect(Price.discounted(1000, percent: 100) == 0)
}
