import Foundation
@testable import Ledger

func makeLedger(_ amounts: [Int]) -> Ledger {
    var ledger = Ledger()
    ledger.entries = normalised(amounts)
    return ledger
}

func normalised(_ amounts: [Int]) -> [Int] {
    amounts.filter { $0 != 0 }
}

func fixtureURL() -> URL? {
    Bundle.module.url(forResource: "ledger", withExtension: "json")
}
