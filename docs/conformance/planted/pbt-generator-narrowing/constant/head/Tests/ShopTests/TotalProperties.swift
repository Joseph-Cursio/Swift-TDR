import PropertyBased
import Shop
import Testing

@Test func totalIsMonotone() async {
    await propertyCheck(count: 100, input: Gen.always(5)) { price in
        #expect(Basket.total([500, price]) >= Basket.total([500]))
    }
}
