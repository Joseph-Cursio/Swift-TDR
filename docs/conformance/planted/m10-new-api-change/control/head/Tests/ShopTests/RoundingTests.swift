import Shop
import Testing

@Test func roundsHalf() {
    let half = Price.halved(25)
    #expect(half == 13)
}
