Feature: What stands behind a finding

  Under its tables the report lists what the test framework said of each failure, and where it was (NO-2). That is what
  you need to agree with a finding, or to dismiss it. Some of what revid knows is only in the comment for GitHub, in the
  JSON or in what `revid classify` prints.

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

    # Swift Testing writes the value the code gave on a line of its own. revid keeps that line in the JSON only. The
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

    # The comment gives the failures of suspicious findings only. This one is at level "verify", in a folded table, and
    # the line at the top says that the test discriminates. Should the comment show the two values as well?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/83
    @undecided
    Scenario: The comment shows neither the old nor the new expected value
      Then the comment mentions "Test quality: new/modified tests: 1 of 1 discriminate (M3)"
      And the comment mentions "M3 Intended behaviour change"
      And the comment does not mention "== 150"
      And the comment does not mention "== 195"

  Rule: A test that never failed has no message, so the report shows neither the old assertion nor the new

    # The test still passes in all four runs, so the finding rests on the edit alone. revid knows what the edit was:
    # `revid classify` prints the reason. Should the report give it, with the test's file and line?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/83
    @undecided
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
      And the report does not mention "150 → 0"
      And the report does not mention "DiscountTests.swift"

  Rule: The comment gives the reasons for the suspicious findings, and the JSON for every finding (FI-6)

    They say why the finding was made, and why it may be harmless. The comment stops after the five worst.

    # The terminal has the rule's ID and title only. "Does not discriminate" means that the test passes without the
    # change as well. `revid rules` prints that reason, for all rules at once. Should the report give it?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/65
    @undecided
    Scenario: Only the comment and the JSON say why a new test that passes without the change is suspicious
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
      And the report mentions "N3 Does not discriminate"
      And the report does not mention "It passes without the change"
      And the report does not mention "edge-case test"
