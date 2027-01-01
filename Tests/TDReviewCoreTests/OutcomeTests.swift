import TDReviewCore
import Testing

@Suite("Outcome taxonomy (§6.5)")
struct OutcomeTests {
    @Test("Only green and red outcomes match a wildcard (FI-3)", arguments: [
        (Outcome.pass, true),
        (.xpass, true),
        (.fail(site: .assertion), true),
        (.error, true),
        (.crash, true),
        (.timeout, true),
        (.dncUnit, false),
        (.dncCollateral, false),
        (.skipped, false),
        (.xfail, false),
        (.flaky(failures: 2, runs: 3), false),
        (.unconfirmed, false),
        (.harnessIncompatible(reason: "new test target"), false),
        (.infra(raw: "weird"), false),
        (.absent, false),
        (.notMeaningful, false),
    ])
    func wildcardMatching(outcome: Outcome, matches: Bool) {
        #expect(outcome.matchesWildcard == matches)
    }

    @Test("XPASS reads as P in every rule")
    func xpassIsGreen() {
        #expect(Outcome.xpass.group == .green)
        #expect(Outcome.xpass.ruleSymbol == "P")
    }

    @Test("DNC(unit) is D; the other DNC kinds have no rule symbol")
    func dncSymbols() {
        #expect(Outcome.dncUnit.ruleSymbol == "D")
        #expect(Outcome.dncCollateral.ruleSymbol == nil)
        #expect(Outcome.dncTarget.ruleSymbol == nil)
    }

    @Test("A failure at an assertion is labelled FAIL@A")
    func failLabel() {
        #expect(Outcome.fail(site: .assertion).label == "FAIL@A")
        #expect(Outcome.fail(site: .setup).label == "FAIL(setup)")
        #expect(Outcome.flaky(failures: 2, runs: 3).label == "FLAKY(2/3)")
    }
}
