import RevidCore
import RevidSwiftProfile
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

    @Test("An ID without a location still parses")
    func noLocation() {
        #expect(RunnerTestID.key(from: "M.S/t()") == TestKey(module: "M", suitePath: ["S"], name: "t()"))
    }

    @Test("Malformed IDs give nil", arguments: ["", "JustAModule", "/t()", "M/"])
    func malformed(id: String) {
        #expect(RunnerTestID.key(from: id) == nil)
    }
}
