import TDReviewCore
import Testing

@Suite("FI-9: never imply a bill of health")
struct DenyListTests {
    @Test("Deny-listed phrases are caught, whatever their case", arguments: [
        "This PR looks clean.",
        "LGTM",
        "lgtm overall",
        "All good here",
        "No issues found",
        "The suite is well-tested",
        "These are high-quality tests",
        "HIGH-QUALITY   TESTS throughout",
        "The block is trustworthy",
        "The property holds",
        "crash-free since base",
        "Proven correct",
        "all   good",
    ])
    func caught(text: String) {
        #expect(!DenyList.violations(in: text).isEmpty)
    }

    @Test("Whole words only: provenance never trips proven", arguments: [
        "Provenance: base 1a2b3c, head 4d5e6f",
        "provenance: author",
        "unsafe pointer in the diff",
        "cleanup of fixtures",
        "0 of 212 tests change outcome between old and new code",
    ])
    func notCaught(text: String) {
        #expect(DenyList.violations(in: text).isEmpty)
    }

    /// TQ-5: a template test fails on "well-tested", "high-quality tests" or "trustworthy".
    @Test("TQ-5: each named phrase is caught by its listed spelling", arguments: [
        ("The suite is well-tested", "well-tested"),
        ("These are high-quality tests", "high-quality tests"),
        ("The block is Trustworthy", "trustworthy"),
    ])
    func tq5Phrases(text: String, phrase: String) {
        #expect(DenyList.violations(in: text) == [phrase])
    }

    @Test("Each phrase is reported once, by its listed spelling")
    func reportsPhrases() {
        #expect(DenyList.violations(in: "Clean and safe, LGTM") == ["clean", "safe", "LGTM"])
    }
}
