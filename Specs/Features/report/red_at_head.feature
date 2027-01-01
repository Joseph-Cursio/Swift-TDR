Feature: Tests that fail on the new code

  The report's first line counts what the change to the code did, and not which tests fail now. So "0 of 5 tests change
  outcome" can stand above a failing test. A line below it says how many tests fail on the new code, and names those
  that didn't fail before. It judges nothing: the level of the finding depends on what made the test fail. No such line
  doesn't mean that every test ran. A plain `swift test` on the branch tells you whether everything passes.

  Rule: A test that fails because it was edited is suspicious, and the line on new and edited tests counts it

    Scenario: The new input doesn't add up to the expected total
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Ledger
        import Testing

        @Test func priceList() { #expect(total([10, 20, 30]) == 60) }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Ledger
        import Testing

        @Test func priceList() { #expect(total([10, 20, 31]) == 60) }
        """
      And the tests give:
        | test                    | R00  | R01    | R10  | R11    |
        | LedgerTests/priceList() | PASS | FAIL@A | PASS | FAIL@A |
      When the pull request is judged
      Then the headline says "0 of 1 tests change outcome between old and new code."
      And the headline says "1 test fails on the new code: LedgerTests/priceList()"
      And the headline says "Test quality: new/modified tests: 1 of 1 red or silenced at head (M9)"
      And the tests' findings are:
        | test                    | finding                      | level      |
        | LedgerTests/priceList() | M9 Modified test red at head | suspicious |

  Rule: A test that fails because a data file in its target's folder was edited is a note, and the first lines name both

    # The same mistake, but the prices are in a file. The old test with the old file passes on the new code (R10), so
    # the code isn't to blame and no outcome counts as changed. The finding is only a note, as the new prices may be
    # meant. But the test fails, and the first lines say so.
    Scenario: If the code and a data file changed, the first lines name the test that fails and the file
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
        """
      And Tests/LedgerTests/Fixtures/prices.csv at base is:
        """
        10,20,30
        """
      And Tests/LedgerTests/Fixtures/prices.csv at head is:
        """
        10,20,31
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Foundation
        import Ledger
        import Testing

        @Test func priceList() throws {
            let file = try String(contentsOfFile: "Tests/LedgerTests/Fixtures/prices.csv", encoding: .utf8)
            let prices = file.split { ",\n".contains($0) }.compactMap { Int($0) }
            #expect(total(prices) == 60)
        }
        """
      And the tests give:
        | test                    | R00  | R01    | R10  | R11    |
        | LedgerTests/priceList() | PASS | FAIL@A | PASS | FAIL@A |
      When the pull request is judged
      Then the headline has the lines:
        """
        0 of 1 tests change outcome between old and new code.
        1 note · held: 0; whether they execute the change: unknown
        1 test fails on the new code: LedgerTests/priceList()
        Test support changed: prices.csv (1 test may use it)
        """
      And the report mentions "S2 Support-dependent outcome · 3 runs agree  prices.csv [support], Ledger.swift:1-1 [static]"
      And the report mentions "[support] = a changed helper, import or data file that the test may use"
      And the comment mentions "1 test fails on the new code: `LedgerTests/priceList()`"
      And the JSON mentions "prices.csv"

    # Nothing but the file changed, so any other result is odd, and a finding about the whole run says so (C2). It
    # doesn't say which test it means, but the line on failing tests does.
    Scenario: If only a data file changed, the first lines also say that a test-only change moved a result
      Given Sources/Ledger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Tests/LedgerTests/Fixtures/prices.csv at base is:
        """
        10,20,30
        """
      And Tests/LedgerTests/Fixtures/prices.csv at head is:
        """
        10,20,31
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Foundation
        import Ledger
        import Testing

        @Test func empty() { #expect(total([]) == 0) }
        @Test func priceList() throws {
            let file = try String(contentsOfFile: "Tests/LedgerTests/Fixtures/prices.csv", encoding: .utf8)
            let prices = file.split { ",\n".contains($0) }.compactMap { Int($0) }
            #expect(total(prices) == 60)
        }
        """
      And the tests give:
        | test                    | R00  | R01    | R10  | R11    |
        | LedgerTests/empty()     | PASS | PASS   | PASS | PASS   |
        | LedgerTests/priceList() | PASS | FAIL@A | PASS | FAIL@A |
      When the pull request is judged
      Then the headline says "1 test fails on the new code: LedgerTests/priceList()"
      And the headline mentions "Run: C2 Test-only change moved outcomes (suspicious): 1 test(s) read differently"
      And the tests' findings are:
        | test                    | finding                      | level   |
        | LedgerTests/empty()     | U1 Held                      | neutral |
        | LedgerTests/priceList() | S2 Support-dependent outcome | note    |

  Rule: A test that failed before in the same way is counted, and only --all and the JSON name it

    # The pull request didn't cause it (U4). If more than a fifth of the tests did so, no test would be compared.
    Scenario: One of five tests has been failing for a while
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Ledger
        import Testing

        @Test func empty() { #expect(total([]) == 0) }
        @Test func one() { #expect(total([5]) == 5) }
        @Test func refund() { #expect(total([5, -5]) == 0) }
        @Test func three() { #expect(total([1, 2, 3]) == 7) }
        @Test func two() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00    | R11    |
        | LedgerTests/empty()  | PASS   | PASS   |
        | LedgerTests/one()    | PASS   | PASS   |
        | LedgerTests/refund() | PASS   | PASS   |
        | LedgerTests/three()  | FAIL@A | FAIL@A |
        | LedgerTests/two()    | PASS   | PASS   |
      When the pull request is judged
      Then the report has the lines:
        """
        0 of 5 tests change outcome between old and new code.
        1 other neutral · held: 4; whether they execute the change: unknown
        1 test fails on the new code · 1 failed on the old code too
        """
      And the comment does not mention "three()"
      And the JSON mentions "three()"
