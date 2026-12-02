import Shop
import Testing

@Test func roundsHalf() {
    let result = Price.halved(25)
    #expect(result == 12)
}
