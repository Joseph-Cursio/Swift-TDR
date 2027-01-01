import TDReviewCore
import TDReviewSwiftProfile
import Testing

@Suite("Runner IDs (SW-5)")
struct RunnerTestIDTests {
    @Test("The trailing source location is stripped from a suite member's ID")
    func suiteMember() throws {
        let runnerID = "LedgerTests.FormatterTests/formatsZeroAmount()/FormatterTests.swift:42:6"
        let key = try #require(RunnerTestID.key(from: runnerID))
        #expect(key == TestKey(module: "LedgerTests", suitePath: ["FormatterTests"], name: "formatsZeroAmount()"))
    }

    @Test("Inserting lines above a test changes no key (ID-2)")
    func locationIndependent() {
        let before = RunnerTestID.key(from: "LedgerTests.FormatterTests/rounds(value:)/FormatterTests.swift:10:6")
        let after = RunnerTestID.key(from: "LedgerTests.FormatterTests/rounds(value:)/FormatterTests.swift:31:6")
        #expect(before != nil)
        #expect(before == after)
    }

    @Test("Nested suites keep their full path; free functions have none")
    func nestingAndFreeFunctions() {
        #expect(RunnerTestID.key(from: "M.Outer.Inner/t()/F.swift:1:1")?.suitePath == ["Outer", "Inner"])
        #expect(RunnerTestID.key(from: "M/t()/F.swift:1:1") == TestKey(module: "M", suitePath: [], name: "t()"))
    }

    @Test("The runner's own spellings, captured by the M0 probe on Swift 6.4", arguments: [
        ("M.freeFunction()/OutcomeProbes.swift:109:2", [String](), "freeFunction()"),
        ("M.Outer/Inner/nested()/OutcomeProbes.swift:105:10", ["Outer", "Inner"], "nested()"),
        ("M.OutcomeProbes/parameterised(value:)/OutcomeProbes.swift:75:6", ["OutcomeProbes"], "parameterised(value:)"),
    ])
    func capturedSpellings(id: String, suitePath: [String], name: String) {
        #expect(RunnerTestID.key(from: id) == TestKey(module: "M", suitePath: suitePath, name: name))
    }

    @Test("Raw identifiers keep their dots and slashes (captured on Swift 6.4)", arguments: [
        ("CRawTests.`half of 3 / 2 is 0.75`()/Raw.swift:2:2", [String](), "`half of 3 / 2 is 0.75`()"),
        ("CRawTests.`Parser.Tests`/`reads v1.2`()/Raw.swift:4:6", ["`Parser.Tests`"], "`reads v1.2`()"),
    ])
    func rawIdentifiers(id: String, suitePath: [String], name: String) {
        #expect(RunnerTestID.key(from: id) == TestKey(module: "CRawTests", suitePath: suitePath, name: name))
    }

    @Test("A suite's ID is not a test: one component without a call")
    func suiteIDIsNotATest() {
        #expect(RunnerTestID.key(from: "SwiftTestingProbeTests.OutcomeProbes") == nil)
    }

    @Test("An ID without a location still parses")
    func noLocation() {
        #expect(RunnerTestID.key(from: "M.S/t()") == TestKey(module: "M", suitePath: ["S"], name: "t()"))
    }

    @Test("Malformed IDs give nil", arguments: ["", "JustAModule", "/t()", "M/"])
    func malformed(id: String) {
        #expect(RunnerTestID.key(from: id) == nil)
    }
}
