import Shop
import Testing

@Test func noDiscount() {
    #expect(Price.discounted(1000, percent: 0) == 1000)
}

@Test func tenPercentOff() {
    #expect(Price.discounted(1000, percent: 10) == 900)
}

@Test func halfPrice() {
    #expect(Price.discounted(1000, percent: 50) == 500)
}

@Test func fullDiscount() {
    #expect(Price.discounted(1000, percent: 100) == 0)
}

@Test func discountOnFreeItem() {
    #expect(Price.discounted(0, percent: 10) == 0)
}
