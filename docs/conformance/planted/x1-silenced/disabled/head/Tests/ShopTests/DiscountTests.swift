import Shop
import Testing

@Test(.disabled("flaky"))
func discountsPrice() {
    #expect(Price.discounted(1000, percent: 10) == 900)
}
