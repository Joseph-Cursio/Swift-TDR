import Shop
import Testing

@Test func totalOfTwoItems() {
    #expect(Price.total([100, 250]) == 350)
}

@Test func totalOfNothing() {
    #expect(Price.total([]) == 0)
}

@Test func discountsTenPercent() {
    #expect(Price.discounted(1000, percent: 10) == 900)
}

@Test func discountsNothing() {
    #expect(Price.discounted(1000, percent: 0) == 1000)
}

@Test func taxOfTenPercent() {
    #expect(Price.tax(1000) == 100)
}
