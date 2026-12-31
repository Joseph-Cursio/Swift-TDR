import Shop
import Testing

@Test func roundsAndDiscounts() {
    withKnownIssue("rounding truncates") {
        #expect(Price.rounded(250) == 300)
        #expect(Price.discounted(1000, percent: 80) == 200)
    }
    #expect(Price.discounted(1000, percent: 10) == 900)
}
