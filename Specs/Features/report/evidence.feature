Feature: What stands behind a finding

  Under its tables the report lists what the test framework said of each failure, and where it was (NO-2). That is what
  you need to agree with a finding, or to dismiss it. Some of what TD-Review knows is only in the JSON or in what
  `td-review classify` prints.

  Rule: A failure is shown with the framework's message and with the value the code gave

    Background:
      Given Sources/Ledger/Discount.swift at base is:
        """swift
        public func reduced(_ price: Int, by percent: Int) -> Int { price - price * percent / 100 }
        """
      And Sources/Ledger/Discount.swift at head is:
        """swift
        public func reduced(_ price: Int, by percent: Int) -> Int { price - price * percent / 1000 }
        """

    Scenario: An XCTest assertion fails
      Given Tests/LedgerTests/DiscountTests.swift, the same at base and head, is:
        """swift
        import Ledger
        import XCTest

        final class DiscountTests: XCTestCase {
            func testQuarter() { XCTAssertEqual(reduced(200, by: 25), 150) }
        }
        """
      And the tests give:
        | test                                  | R00  | R11    |
        | LedgerTests.DiscountTests/testQuarter | PASS | FAIL@A |
      And the failures are:
        | test                                  | cell | message                                                | place                                   |
        | LedgerTests.DiscountTests/testQuarter | R11  | XCTAssertEqual failed: ("195") is not equal to ("150") | Tests/LedgerTests/DiscountTests.swift:5 |
      When the pull request is judged
      Then the report has the lines:
        """
        Evidence:
          LedgerTests.DiscountTests/testQuarter R11 FAIL@A: XCTAssertEqual failed: ("195") is not equal to ("150") (Tests/LedgerTests/DiscountTests.swift:5)
        """

    # Swift Testing writes the value the code gave on a line of its own. TD-Review keeps that line in the JSON only. The
    # report and the comment print "Expectation failed: reduced(200, by: 25) == 150", which doesn't say what the code
    # gave. To learn that it was 195, a reviewer has to run the test. NO-2 asks for the values if there are any.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/57
    @wip
    Scenario: A Swift Testing expectation fails
      Given Tests/LedgerTests/DiscountTests.swift, the same at base and head, is:
        """swift
        import Ledger
        import Testing

        @Test func quarter() { #expect(reduced(200, by: 25) == 150) }
        """
      And the tests give:
        | test                  | R00  | R11    |
        | LedgerTests/quarter() | PASS | FAIL@A |
      And the failures are:
        | test                  | cell | message                                         | detail                     |
        | LedgerTests/quarter() | R11  | Expectation failed: reduced(200, by: 25) == 150 | reduced(200, by: 25) → 195 |
      When the pull request is judged
      Then the JSON mentions "reduced(200, by: 25) → 195"
      And the report mentions "195"
      And the comment mentions "195"

  Rule: When an expected value was changed, the failures show the old one and the new one

    A mistake in the code and a test edited to fit it give the same four results as an intended change (M3). Only a
    reader can tell them apart, by the two values.

    # 200 with 25 percent off is 150. The pull request breaks the sum, and changes the test to expect what it now gives.
    Background:
      Given Sources/Ledger/Discount.swift at base is:
        """swift
        public func reduced(_ price: Int, by percent: Int) -> Int { price - price * percent / 100 }
        """
      And Sources/Ledger/Discount.swift at head is:
        """swift
        public func reduced(_ price: Int, by percent: Int) -> Int { price - price * percent / 1000 }
        """
      And Tests/LedgerTests/DiscountTests.swift at base is:
        """swift
        import Ledger
        import Testing

        @Test func quarter() { #expect(reduced(200, by: 25) == 150) }
        """
      And Tests/LedgerTests/DiscountTests.swift at head is:
        """swift
        import Ledger
        import Testing

        @Test func quarter() { #expect(reduced(200, by: 25) == 195) }
        """
      And the tests give:
        | test                  | R00  | R01    | R10    | R11  |
        | LedgerTests/quarter() | PASS | FAIL@A | FAIL@A | PASS |
      And the failures are:
        | test                  | cell | message                                         | place                                      |
        | LedgerTests/quarter() | R01  | Expectation failed: reduced(200, by: 25) == 195 | Tests/LedgerTests/DiscountTests.swift:4:24 |
        | LedgerTests/quarter() | R10  | Expectation failed: reduced(200, by: 25) == 150 | Tests/LedgerTests/DiscountTests.swift:4:24 |
      When the pull request is judged

    # R01 is the new test on the old code, and R10 the old test on the new code.
    Scenario: The report in the terminal shows the old and the new expected value
      Then the tests' findings are:
        | test                  | finding                      | level  |
        | LedgerTests/quarter() | M3 Intended behaviour change | verify |
      And the report has the lines:
        """
        Evidence:
          LedgerTests/quarter() R01 FAIL@A: Expectation failed: reduced(200, by: 25) == 195 (Tests/LedgerTests/DiscountTests.swift:4:24)
          LedgerTests/quarter() R10 FAIL@A: Expectation failed: reduced(200, by: 25) == 150 (Tests/LedgerTests/DiscountTests.swift:4:24)
        """

    # The comment quotes the failures of suspicious findings only, and this one is at level "verify", in a folded table.
    Scenario: The comment shows both values with the edited test
      Then the comment mentions "M3 Intended behaviour change"
      And the comment has the lines:
        """
        **Edited tests**

        - `LedgerTests/quarter()` (`Tests/LedgerTests/DiscountTests.swift:4`): `expected 150 → 195`
        """

  Rule: The report says what was edited in a test, and where the test is (E143)

    A finding such as "Possibly weakened" is a request to look at an edit. A test that passes in all four runs has no
    failure message that would show it.

    Scenario: An assertion now accepts almost anything
      Given Sources/Ledger/Discount.swift, the same at base and head, is:
        """swift
        public func reduced(_ price: Int, by percent: Int) -> Int { price - price * percent / 100 }
        """
      And Tests/LedgerTests/DiscountTests.swift at base is:
        """swift
        import Ledger
        import Testing

        @Test func quarter() { #expect(reduced(200, by: 25) == 150) }
        """
      And Tests/LedgerTests/DiscountTests.swift at head is:
        """swift
        import Ledger
        import Testing

        @Test func quarter() { #expect(reduced(200, by: 25) > 0) }
        """
      And the tests give:
        | test                  | R00  | R01  | R10  | R11  |
        | LedgerTests/quarter() | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the change classes are:
        | test                  | class              | reason                   |
        | LedgerTests/quarter() | modified-assertive | == → >; expected 150 → 0 |
      And the report mentions "M2 Possibly weakened (changed)  no changed symbol referenced"
      And the report has the lines:
        """
        Edited tests:
          LedgerTests/quarter() (Tests/LedgerTests/DiscountTests.swift:4): == → >; expected 150 → 0
        """
      And the comment has the lines:
        """
        **Edited tests**

        - `LedgerTests/quarter()` (`Tests/LedgerTests/DiscountTests.swift:4`): `== → >`; `expected 150 → 0`
        """
      And the JSON mentions "expected 150 → 0"

    Scenario: A case of a parameterised test expects another value
      Given Sources/Ledger/Discount.swift at base is:
        """swift
        public func reduced(_ price: Int, by percent: Int) -> Int { price - price * percent / 100 }
        """
      And Sources/Ledger/Discount.swift at head is:
        """swift
        public func reduced(_ price: Int, by percent: Int) -> Int { price - price * percent / 1000 }
        """
      And Tests/LedgerTests/DiscountTests.swift at base is:
        """swift
        import Ledger
        import Testing

        @Test(arguments: [(200, 0, 200), (200, 25, 150)])
        func prices(price: Int, percent: Int, expected: Int) { #expect(reduced(price, by: percent) == expected) }
        """
      And Tests/LedgerTests/DiscountTests.swift at head is:
        """swift
        import Ledger
        import Testing

        @Test(arguments: [(200, 0, 200), (200, 25, 195)])
        func prices(price: Int, percent: Int, expected: Int) { #expect(reduced(price, by: percent) == expected) }
        """
      And the tests give:
        | test                                         | R00  | R01    | R10    | R11  |
        | LedgerTests/prices(price:percent:expected:) | PASS | FAIL@A | FAIL@A | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                                         | finding                      | level  |
        | LedgerTests/prices(price:percent:expected:) | M3 Intended behaviour change | verify |
      And the report mentions "arguments changed; case (200, 25, 150) → (200, 25, 195)"
      And the comment mentions "`case (200, 25, 150) → (200, 25, 195)`"

  Rule: The report says why each finding was made, why it may be harmless, and what its labels mean (FI-6, E136)

    The terminal has the reasons once for each rule, below the table. The comment has them for the five worst findings,
    and the JSON for every one.

    Scenario: A new test that passes without the change as well
      Given Sources/Ledger/Discount.swift at base is:
        """swift
        public func reduced(_ price: Int, by percent: Int) -> Int { price - price * percent / 100 }
        """
      And Sources/Ledger/Discount.swift at head is:
        """swift
        public func reduced(_ price: Int, by percent: Int) -> Int { max(0, price - price * percent / 100) }
        """
      And Tests/LedgerTests/PriceTests.swift, the same at base and head, is:
        """swift
        import Ledger
        import Testing

        @Test func fullPrice() { #expect(reduced(200, by: 0) == 200) }
        """
      And Tests/LedgerTests/DiscountTests.swift at head is:
        """swift
        import Ledger
        import Testing

        @Test func quarter() { #expect(reduced(200, by: 25) == 150) }
        """
      And the tests give:
        | test                    | R00  | R01  | R11  |
        | LedgerTests/fullPrice() | PASS |      | PASS |
        | LedgerTests/quarter()   |      | PASS | PASS |
      When the pull request is judged
      Then the comment mentions "**Why flagged:** It passes without the change"
      And the comment mentions "**Why this might be benign:** A characterisation or edge-case test"
      And the JSON mentions "It passes without the change"
      And the JSON mentions "A characterisation or edge-case test"
      And the report has the lines:
        """
        Why flagged:
          N3: It passes without the change
            may be harmless: A characterisation or edge-case test
        """
      And the report mentions "R01 = old code, new tests"
      And the report mentions "suspicious = the change or its tests may be wrong"
      And the comment mentions "`R01` old code, new tests"

    Scenario: The report explains only the labels it uses
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(1, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Ledger
        import Testing

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R11    |
        | LedgerTests/totals() | PASS | FAIL@A |
      When the pull request is judged
      Then the report mentions "FAIL@A = a check in the test itself failed"
      And the report mentions "suspicious = the change or its tests may be wrong"
      And the report does not mention "FLAKY"
      And the report does not mention "expected ="
      And the report does not mention "held ="

  Rule: The report ends with a short account of the run, and with "--provenance" a full one (RP-1, E136)

    Background:
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total() -> Int { 3 }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total() -> Int { 1 + 2 }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger
        @Test func totals() { #expect(total() == 3) }
        """

    Scenario: The short one has the commits, the limits and what was unusual
      When the command is "td-review pr"
      Then it exits with 0
      And it mentions "Provenance: shortened (--provenance prints all of it)"
      And it mentions "integrity (NFR-11)"
      And it does not mention "cache hits"
      And it does not mention "watchdog: 120"

    Scenario: A setting that was changed is named in the short one too
      When the command is "td-review pr --watchdog 60"
      Then it mentions "watchdog: 60 (command line (--watchdog))"
      And it does not mention "known_flaky: none"

    Scenario: The full one
      When the command is "td-review pr --provenance"
      Then it exits with 0
      And it mentions "cache hits"
      And it mentions "watchdog: 120"
      And it mentions "Timing (wall clock"
