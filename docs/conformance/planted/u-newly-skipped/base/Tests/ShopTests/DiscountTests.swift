import Shop
import Testing

@Test(.enabled(if: Features.discounts))
func appliesDiscount() {
    #expect(Price.discounted(1000, percent: 10) == 900)
}
