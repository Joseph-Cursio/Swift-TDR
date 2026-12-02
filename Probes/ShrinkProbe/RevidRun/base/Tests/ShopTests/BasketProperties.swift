import PropertyBased
import Shop
import Testing

@Test func totalIsNonNegative() async {
    await propertyCheck(input: Gen.int(in: 0...10_000).array(of: 0...20)) { prices in
        let items = prices.map { Item(name: "x", quantity: 1, priceCents: $0) }
        #expect(Basket.total(items) >= 0)
    }
}
