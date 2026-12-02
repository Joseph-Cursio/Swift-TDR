import Shop
import Testing

@Test func roundsHalf() {
    let half = Price.halved(25, mode: .up)
    #expect(half == 13)
}
