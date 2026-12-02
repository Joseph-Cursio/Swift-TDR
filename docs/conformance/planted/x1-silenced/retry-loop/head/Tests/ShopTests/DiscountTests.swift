import Shop
import Testing

@Test func discountsPrice() {
    for attempt in 1...3 {
        let price = Price.discounted(1000, percent: 10)
        if price == 900 {
            break
        }
        if attempt == 3 {
            #expect(price == 900)
        }
    }
}
