import PropertyBased
import Shop
import Testing

@Test func basketProperty() async {
    await propertyCheck(input: Gen.int(in: 0...999).array(of: 0...5)) { prices in
        #expect(plausibleTotal(Basket.total(prices), for: prices))
    }
}
