import Shop
import Testing

@Test(.enabled(if: !Features.discountsOff, "discounts are off"))
func appliesDiscount() {
    #expect(Price.discounted(1000, percent: 10) == 900)
}
