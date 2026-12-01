@testable import DocLint
import Testing

@Suite("Doc-lint definitions")
struct DefinitionParserTests {
    @Test("Table rows whose first cell is the ID, plain or bold, define requirements")
    func tableRows() {
        let requirements = SyntheticSpec.definitions.requirements
        #expect(requirements["EX-1"]?.lines == [9])
        #expect(requirements["EX-2"]?.lines == [10])
        #expect(requirements["EX-3"] != nil)
    }

    @Test("Bold leads with a priority define requirements, suffix letters included")
    func boldLeads() {
        let requirements = SyntheticSpec.definitions.requirements
        #expect(requirements["SW-13"] != nil)
        #expect(requirements["SW-16a"] != nil)
        #expect(requirements["SW-16b"] != nil)
        #expect(requirements["SW-16"] == nil)
    }

    @Test("Mentions, rows led by more than the ID and fenced lines define nothing")
    func nonDefinitions() {
        let requirements = SyntheticSpec.definitions.requirements
        #expect(requirements["FI-10"] == nil)
        #expect(requirements["SM-7"] == nil)
        #expect(requirements["EX-8"] == nil)
        #expect(requirements.keys.sorted() == ["EX-1", "EX-2", "EX-3", "SW-13", "SW-16a", "SW-16b"])
    }

    @Test("Numbered headings, the appendix and its subsections define sections")
    func sections() {
        let sections = SyntheticSpec.definitions.sections
        #expect(sections.keys.sorted() == ["§12.4", "§7", "§7.4", "§A", "§A.1"])
    }

    @Test("Decisions are bold paragraph leads carrying the record's letter")
    func decisions() {
        let decisions = SyntheticSpec.definitions.decisions
        #expect(decisions.keys.sorted() == ["E1", "E2"])
        #expect(decisions["E1"]?.path == SyntheticSpec.decisionsPath)
        #expect(decisions["E1"]?.lines == [3])
    }

    @Test("An ID defined twice is reported at its second definition with both lines")
    func definedTwice() {
        let text = "| EX-8 | One |\n| EX-9 | Other |\n| EX-8 | Again |\n"
        let definitions = Definitions.parse(
            specification: SourceText(path: "docs/spec.md", text: text, role: .specification),
            decisionRecords: []
        )
        #expect(definitions.duplicateViolations().map(\.description) == [
            "docs/spec.md:3: EX-8 is defined twice (lines 1, 3)",
        ])
    }

    @Test("Three definitions say how many")
    func definedThreeTimes() {
        let text = "- **SW-13 (P0)** One.\n- **SW-13 (P0)** Two.\n| SW-13 | Three |\n"
        let definitions = Definitions.parse(
            specification: SourceText(path: "docs/spec.md", text: text, role: .specification),
            decisionRecords: []
        )
        #expect(definitions.duplicateViolations().map(\.message) == ["SW-13 is defined 3 times (lines 1, 2, 3)"])
    }
}
