import PropertyBased
import Shop
import Testing

@Test func totalIsMonotone() async {
    await propertyCheck(count: 100, input: Gen.int(in: 0...999).filter { $0 % 2 == 0 }) { price in
        #expect(Basket.total([500, price]) >= Basket.total([500]))
    }
}
