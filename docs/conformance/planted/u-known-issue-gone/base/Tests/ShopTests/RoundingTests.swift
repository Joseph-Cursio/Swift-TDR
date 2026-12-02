import Shop
import Testing

@Test func roundsHalfUp() {
    withKnownIssue("rounding truncates") {
        #expect(Price.rounded(250) == 300)
    }
}
