import Shop
import Testing

func checkDiscounts() {
    #expect(Price.discount(1005, percent: 10) == 101)
    #expect(Price.discount(1000, percent: 10) == 100)
}
