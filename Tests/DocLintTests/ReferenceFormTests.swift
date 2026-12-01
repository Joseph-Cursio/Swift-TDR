@testable import DocLint
import Testing

@Suite("Doc-lint reference forms")
struct ReferenceFormTests {
    @Test("Requirement IDs, ranges and lists expand to every ID they name", arguments: [
        ("EX-8", ["EX-8"]),
        ("/// SW-13: body hash", ["SW-13"]),
        ("SW-16a and SW-1b", ["SW-16a", "SW-1b"]),
        ("EX-10's tail", ["EX-10"]),
        ("EX-1–6", ["EX-1", "EX-2", "EX-3", "EX-4", "EX-5", "EX-6"]),
        ("EX-1 to EX-6", ["EX-1", "EX-2", "EX-3", "EX-4", "EX-5", "EX-6"]),
        ("UC-1 to\nUC-4", ["UC-1", "UC-2", "UC-3", "UC-4"]),
        ("NFR-8 to NFR-10", ["NFR-8", "NFR-9", "NFR-10"]),
        ("RP-1–RP-3", ["RP-1", "RP-2", "RP-3"]),
        ("SW-1a–SW-3", ["SW-1a", "SW-2", "SW-3"]),
        ("UC-5a–d", ["UC-5a", "UC-5b", "UC-5c", "UC-5d"]),
        ("IN-1–3, 6", ["IN-1", "IN-2", "IN-3", "IN-6"]),
        ("CM-2–6, 9, 10", ["CM-2", "CM-3", "CM-4", "CM-5", "CM-6", "CM-9", "CM-10"]),
        ("CM-1–3, 18–20", ["CM-1", "CM-2", "CM-3", "CM-18", "CM-19", "CM-20"]),
        ("EX-5/6", ["EX-5", "EX-6"]),
        ("CL-2/CL-3", ["CL-2", "CL-3"]),
        ("VA-7/8/9", ["VA-7", "VA-8", "VA-9"]),
        ("SW-1, 1a, 2, 5a", ["SW-1", "SW-1a", "SW-2", "SW-5a"]),
        ("(SW-5, 5a)", ["SW-5", "SW-5a"]),
        ("WL-2, 3, 5; C1a", ["WL-2", "WL-3", "WL-5"]),
        ("TK-13, 14 and 15.", ["TK-13", "TK-14", "TK-15"]),
        ("TQ-5–TK-10", ["TQ-5", "TK-10"]),
        ("EX-5/6 runs", ["EX-5", "EX-6"]),
        ("the VA-7/8/9 profiles", ["VA-7", "VA-8", "VA-9"]),
        ("NZ-1, 2 — then", ["NZ-1", "NZ-2"]),
        (#"let text = "IN-1, 2\n""#, ["IN-1", "IN-2"]),
        ("NFR-8 to 10.", ["NFR-8", "NFR-9", "NFR-10"]),
        ("EX-1-3.", ["EX-1", "EX-2", "EX-3"]),
        ("EX-1 - EX-3 run", ["EX-1", "EX-2", "EX-3"]),
        ("NFR-8 through NFR-10", ["NFR-8", "NFR-9", "NFR-10"]),
        ("SW-9" + "A", ["SW-9" + "A"]), // split so the repository lint does not read the typo
    ])
    func requirements(text: String, expected: [String]) {
        #expect(SyntheticSpec.ids(text, kinds: [.requirement]) == expected)
    }

    @Test("A list continues past a parenthetical without digits (the §16 roadmap rows)", arguments: [
        ("CF-1 (core), 2, 3;", ["CF-1", "CF-2", "CF-3"]),
        (
            "CM-2–4, 16 (coverage half and not-run line), 18, 19, 20;",
            ["CM-2", "CM-3", "CM-4", "CM-16", "CM-18", "CM-19", "CM-20"]
        ),
        (
            "CM-1–3, 16 (coverage half and not-run line), 18–20;",
            ["CM-1", "CM-2", "CM-3", "CM-16", "CM-18", "CM-19", "CM-20"]
        ),
        ("EX-1–2, 8 (EX-10 with its cutoff); NO-1", ["EX-1", "EX-2", "EX-8", "EX-10", "NO-1"]),
        ("EX-10 (with its resolution cutoff), and more", ["EX-10"]),
    ])
    func parentheticals(text: String, expected: [String]) {
        #expect(SyntheticSpec.ids(text, kinds: [.requirement]) == expected)
    }

    @Test("A range or list wraps to the next comment or quote line", arguments: [
        ("/// IN-1–3,\n/// 6.", ["IN-1", "IN-2", "IN-3", "IN-6"]),
        ("/// EX-1–\n/// 3.", ["EX-1", "EX-2", "EX-3"]),
        ("> UC-1 to\n> UC-3", ["UC-1", "UC-2", "UC-3"]),
        ("// see VA-7\n/// 8 profiles", ["VA-7"]),
    ])
    func wrappedLines(text: String, expected: [String]) {
        #expect(SyntheticSpec.ids(text, kinds: [.requirement]) == expected)
    }

    @Test("Decision IDs and their ranges", arguments: [
        ("E62", ["E62"]),
        ("(E3's amendment)", ["E3"]),
        ("E44, E45", ["E44", "E45"]),
        ("D19–D23", ["D19", "D20", "D21", "D22", "D23"]),
        ("E63-E65", ["E63", "E64", "E65"]),
        ("E13–15", ["E13", "E14", "E15"]),
        ("E1–D3", ["E1", "D3"]),
        ("D1, 2, 3.", ["D1", "D2", "D3"]),
        ("E13 to 15.", ["E13", "E14", "E15"]),
        ("E13 through E15", ["E13", "E14", "E15"]),
        ("E1 - E3 here", ["E1", "E2", "E3"]),
        ("E63-65.", ["E63", "E64", "E65"]),
        ("per-E62", ["E62"]),
    ])
    func decisions(text: String, expected: [String]) {
        #expect(SyntheticSpec.ids(text, kinds: [.decision]) == expected)
    }

    @Test("Section references and their ranges", arguments: [
        ("§12.6", ["§12.6"]),
        ("§A.1", ["§A.1"]),
        ("ends at §6.5.", ["§6.5"]),
        ("§16's roadmap", ["§16"]),
        ("§2, item 4", ["§2"]),
        ("§12.6/§12.10", ["§12.6", "§12.10"]),
        ("§7.6–§7.8", ["§7.6", "§7.7", "§7.8"]),
        ("§7.2–7.3", ["§7.2", "§7.3"]),
        ("§6.3–7.1", ["§6.3", "§7.1"]),
        ("§§1–3 and 13–15", ["§1", "§2", "§3", "§13", "§14", "§15"]),
        ("§12.8–10", ["§12.8", "§12.9", "§12.10"]),
        ("§12.8–§13", ["§12.8", "§13"]),
        ("§A.1–3", ["§A.1", "§A.2", "§A.3"]),
        ("§7.6-7.8", ["§7.6", "§7.7", "§7.8"]),
        ("§ 12", ["§12"]),
        ("§7.6, 7.8.", ["§7.6", "§7.8"]),
        ("Appendix A.1's wording", ["§A.1"]),
        ("the Appendix A golden", ["§A"]),
        ("Appendix B", ["§B"]),
    ])
    func sections(text: String, expected: [String]) {
        #expect(SyntheticSpec.ids(text, kinds: [.section]) == expected)
    }

    @Test("A range or list keeps the text it was read from")
    func writtenText() {
        let references = ReferenceScanner(kinds: [.requirement]).scan("see IN-1–3,\n  6.").references
        #expect(references.map(\.written) == Array(repeating: "IN-1–3, 6", count: 4))
        #expect(references.map(\.offset) == Array(repeating: 4, count: 4))
    }

    @Test("A wrapped range keeps its text without the comment markers")
    func wrappedWrittenText() {
        let references = ReferenceScanner(kinds: [.requirement]).scan("/// IN-1–3,\n/// 6.").references
        #expect(Set(references.map(\.written)) == ["IN-1–3, 6"])
    }

    @Test("A range that runs backwards is malformed, not expanded")
    func backwardsRange() {
        // Split so the repository lint does not read the malformed range in this file.
        let written = "EX-6" + "–2"
        let result = ReferenceScanner(kinds: [.requirement]).scan("see \(written).")
        #expect(result.references.isEmpty)
        #expect(result.malformed.map(\.written) == [written])
    }
}
