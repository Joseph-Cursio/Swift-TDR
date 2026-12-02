import PropertyBased
import Shop
import Testing

@Test func flipsParity() async {
    await propertyCheck(count: 1, input: Gen.int(in: 1...1)) { n in
        #expect(Parity.flip(n) % 2 != n % 2)
    }
}
