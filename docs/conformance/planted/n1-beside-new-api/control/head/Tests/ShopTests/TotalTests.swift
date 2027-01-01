import Shop
import Testing

@Test func totalOfTwoItems() {
    #expect(Price.total([100, 250]) == 350)
}

@Test func discountsPrice() {
    #expect(Price.discounted(1_000, percent: 10) == 900)
}

func twice(_ cents: Int) -> Int { Price.doubled(cents) }

@Test func doublesPrice() {
    #expect(twice(100) == 200)
}
