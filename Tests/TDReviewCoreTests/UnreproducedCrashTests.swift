@testable import TDReviewCore
import Testing

/// CR1's per-run record (EX-9, E101): one per `rerunFor`, processes summed, tests unioned and sorted.
@Suite("CR1 records: merging and the selection run (E101)")
struct UnreproducedCrashTests {
    private static func key(_ name: String) -> PlacedTest {
        PlacedTest(key: TestKey(module: "LibTests", suitePath: [], name: name))
    }

    @Test("merged: nothing, one record, and many records per run")
    func merged() {
        #expect(UnreproducedCrash.merged([]).isEmpty)
        let one = UnreproducedCrash(processes: 1, suspects: [Self.key("b()"), Self.key("a()")], rerunAlone: [])
        #expect(UnreproducedCrash.merged([one]) == [one])
        #expect(one.suspects == [Self.key("a()"), Self.key("b()")], "the initializer sorts")

        let records = [
            UnreproducedCrash(processes: 1, suspects: [Self.key("x()")], rerunAlone: [Self.key("x()")], rerunFor: .r10),
            UnreproducedCrash(processes: 1, suspects: [Self.key("b()")], rerunAlone: [Self.key("b()")]),
            UnreproducedCrash(processes: 2, suspects: [Self.key("y()")], rerunAlone: [], rerunFor: .r01),
            UnreproducedCrash(processes: 2, suspects: [Self.key("a()"), Self.key("b()")], rerunAlone: []),
        ]
        let merged = UnreproducedCrash.merged(records)
        #expect(merged.map(\.rerunFor) == [nil, .r01, .r10], "own run first, then by rerunFor")
        #expect(merged[0] == UnreproducedCrash(
            processes: 3, suspects: [Self.key("a()"), Self.key("b()")], rerunAlone: [Self.key("b()")]
        ))
        #expect(UnreproducedCrash.merged(records.reversed()) == merged)
    }

    @Test("Tests that share a key are several suspects, by file and line; one test in two records is one (E119)")
    func sharedKey() {
        let key = Self.key("o(_:)").key
        let tests = [("A.swift", 3), ("A.swift", 7), ("B.swift", 3)].map { PlacedTest(key: key, file: $0, line: $1) }
        let one = UnreproducedCrash(processes: 1, suspects: tests.reversed(), rerunAlone: [tests[1]])
        #expect(one.suspects == tests)
        let merged = UnreproducedCrash.merged([one, one])
        #expect(merged.map(\.suspects) == [tests] && merged.map(\.rerunAlone) == [[tests[1]]])
    }

    @Test("rerun(for:) names the hybrid and keeps the rest")
    func rerunFor() {
        let record = UnreproducedCrash(processes: 2, suspects: [Self.key("a()")], rerunAlone: [Self.key("a()")])
        let selection = record.rerun(for: .r01)
        #expect(selection.rerunFor == .r01)
        #expect(selection.processes == 2 && selection.suspects == record.suspects)
        #expect(selection.rerunAlone == record.rerunAlone)
    }

    @Test("ArmResult: the flag reads the records; the initializer merges them")
    func armResult() {
        #expect(!ArmResult(arm: .r11, status: .ran).unreproducedCrash)
        let record = UnreproducedCrash(processes: 1, suspects: [], rerunAlone: [])
        let arm = ArmResult(arm: .r11, status: .ran, unreproducedCrashes: [record, record])
        #expect(arm.unreproducedCrash)
        #expect(arm.unreproducedCrashes == [UnreproducedCrash(processes: 2, suspects: [], rerunAlone: [])])
    }
}
