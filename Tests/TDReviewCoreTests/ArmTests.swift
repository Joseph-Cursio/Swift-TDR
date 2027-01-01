import TDReviewCore
import Testing

@Suite("Run matrix (§6.6)")
struct ArmTests {
    @Test("Each arm pairs one production revision with one test tree", arguments: Arm.allCases)
    func roundTrip(arm: Arm) {
        #expect(Arm(production: arm.production, tests: arm.tests) == arm)
    }

    @Test("R01 and R10 are the hybrid arms")
    func hybrids() {
        #expect(Arm.allCases.filter(\.isHybrid) == [.r01, .r10])
    }

    @Test("Tiers add arms in order, and Tier 2 is the default (EX-1)")
    func tiers() {
        #expect(Tier.zero.arms == [.r00, .r11])
        #expect(Tier.one.arms == [.r00, .r01, .r11])
        #expect(Tier.two.arms == Arm.allCases)
        #expect(Tier.default == .two)
    }
}
