@testable import TDReviewCorpus
import Testing

@Suite("§13.3: the ledger keeps draws in order, never twice, and opened once")
struct LedgerTests {
    private func entry(_ name: String) -> LedgerEntry {
        LedgerEntry(
            name: name, split: .evaluation, seed: "s|\(name)", repos: 3, perRepo: 2, asOf: CorpusFixtures.asOf,
            frameSha256: "f", revidCommit: "abc", revidDirty: false, ruleTable: "0123456789ab", opened: false
        )
    }

    @Test("Appending keeps creation order and refuses a name twice")
    func append() throws {
        let ledger = try Ledger().appending(entry("t1")).appending(entry("m1"))
        #expect(ledger.draws.map(\.name) == ["t1", "m1"])
        #expect(throws: CorpusError.self) { try ledger.appending(entry("t1")) }
        #expect(ledger.entries(before: "m1").map(\.name) == ["t1"])
        #expect(ledger.entries(before: "t1").isEmpty)
    }

    @Test("Opening records the first opening commit and keeps it")
    func opening() throws {
        let ledger = try Ledger().appending(entry("m1"))
        let opened = try ledger.opening("m1", revidCommit: "first")
        let again = try opened.opening("m1", revidCommit: "second")
        #expect(again.entry(named: "m1")?.opened == true)
        #expect(again.entry(named: "m1")?.openedRevidCommit == "first")
        #expect(throws: CorpusError.self) { try ledger.opening("nope", revidCommit: "x") }
    }
}
