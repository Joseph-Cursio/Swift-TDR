import PropertyBased
import Shop
import Testing

@Test(.fixedSeed("AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA=")) func totalIsMonotone() async {
    await propertyCheck(count: 100, input: Gen.int(in: 0...999)) { cents in
        #expect(Basket.total([500, cents]) >= Basket.total([500]))
    }
}
