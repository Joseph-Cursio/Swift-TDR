import Foundation
import Testing
@testable import Ledger

@Suite(.tags(.ledger))
struct LedgerSuite {
    let opening: Int

    init() {
        opening = 0
    }

    @Test func totalsEntries() {
        #expect(makeLedger([1, 2]).total == 3)
    }

    @Test("Each amount alone", arguments: [1, 5, 10])
    func singleAmount(amount: Int) {
        #expect(makeLedger([amount]).total == amount + opening)
    }

    @Test(.disabled("rounding not decided"))
    func roundsHalfAway() {
        #expect(makeLedger([]).total == 0)
    }

    @Test func readsFixture() throws {
        #expect(fixtureURL() != nil)
    }

    #if os(macOS)
    @Test func macOnly() {
        #expect(Ledger().total == opening)
    }
    #endif
}

extension Tag {
    @Tag static var ledger: Self
}
