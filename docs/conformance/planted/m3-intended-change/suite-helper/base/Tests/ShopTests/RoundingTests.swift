import Shop
import Testing

@Suite struct RoundingTests {
    func expectHalved(_ cents: Int) {
        let half = Price.halved(cents)
        #expect(half == 12)
    }

    @Test func roundsHalf() {
        expectHalved(25)
    }
}
