@testable import TDReviewSwiftProfile
import Testing

/// SW-11, EX-4: when a per-target repair round gives the target up as DNC(target), and why.
@Suite("SW-11: a target is given up on a stopped build, a link error, an unlocated error or the round limit")
struct RepairGiveUpTests {
    struct Round: CustomTestStringConvertible, Sendable {
        var timedOut = false
        var freshErrors: Int
        var round: Int
        var limit = 5
        var hasLinkError = false
        var expected: String?

        var testDescription: String { expected ?? "continues at round \(round) of \(limit)" }
    }

    @Test("SW-11: each give-up reason, and the rounds that go on", arguments: [
        Round(timedOut: true, freshErrors: 2, round: 1, expected: "the build showed no progress"),
        Round(freshErrors: 0, round: 1, hasLinkError: true, expected: "link error"),
        Round(freshErrors: 0, round: 1, expected: "no location"),
        Round(freshErrors: 1, round: 5, expected: "round limit (5)"),
        Round(freshErrors: 2, round: 1, limit: 1, expected: "round limit (1)"),
        Round(freshErrors: 1, round: 4),
        Round(freshErrors: 3, round: 1, hasLinkError: true),
    ])
    func reason(_ round: Round) {
        let reason = SwiftWorkspace.giveUpReason(
            timedOut: round.timedOut, freshErrors: round.freshErrors, round: round.round, limit: round.limit,
            hasLinkError: round.hasLinkError
        )
        #expect(reason == round.expected)
    }
}
