@testable import DocLint
import Testing

@Suite("Doc-lint false-positive guards")
struct FalsePositiveTests {
    @Test("Text that only looks like a reference reads as none", arguments: [
        "UTF-8, SHA-256, SHA-1 and ISO-8601",
        "see https://example.com/specs/SW-13#EX-8 for more",
        "[the notes](docs/EX-8%20notes.md)",
        "<https://example.com/§12.6>",
        "SW-16ab",
        "Myers 1986 §4b",
        "§12.6b",
        #"0xE1, \u{E2}, #E3, R-E4"#,
        "U1, M3, X1r, R00, M1 and C1a",
        "the appendix A of a paper",
    ])
    func noReference(text: String) {
        #expect(SyntheticSpec.ids(text).isEmpty)
    }

    @Test("A longer prefix is not read as a shorter one")
    func longerPrefix() {
        #expect(SyntheticSpec.ids("NG-1 and NFR-2", kinds: [.requirement]) == ["NG-1", "NFR-2"])
    }

    @Test("A bare number followed by a word is not a list item", arguments: [
        ("SW-23, 2,000 tests", ["SW-23"]),
        ("SW-20, 120 s watchdog", ["SW-20"]),
        ("EX-5, 3 of them", ["EX-5"]),
        ("EX-5, 2–3 runs", ["EX-5"]),
        ("SW-20 to 120 s watchdog", ["SW-20"]),
        ("EX-1-2 ms", ["EX-1"]),
        ("EX-1 - 3 tests", ["EX-1"]),
        ("CF-1 (P0), 2, 3.", ["CF-1"]),
    ])
    func countsAreNotListItems(text: String, expected: [String]) {
        #expect(SyntheticSpec.ids(text, kinds: [.requirement]) == expected)
    }

    @Test("A bare decision or section number followed by a word is not a list item or range end", arguments: [
        ("E13 to 15 runs", ["E13"]),
        ("D1, 2 tests", ["D1"]),
        ("§2, 3 rows", ["§2"]),
        ("R-E4 and x-§9b", []),
    ])
    func countsAfterDecisionsAndSections(text: String, expected: [String]) {
        #expect(SyntheticSpec.ids(text, kinds: [.decision, .section]) == expected)
    }

    @Test("D and E tokens are not decisions in the PRD or other prose")
    func decisionsOnlyWhereUnambiguous() {
        #expect(!FileRole.specification.kinds.contains(.decision))
        #expect(!FileRole.document.kinds.contains(.decision))
        #expect(!FileRole.shellScript.kinds.contains(.decision))
        #expect(SyntheticSpec.violations(in: "E62 and D19", role: .specification).isEmpty)
        #expect(SyntheticSpec.violations(in: "E62", role: .swiftSource) == [
            "Sources/Example.swift:1: unknown decision E62",
        ])
    }
}
