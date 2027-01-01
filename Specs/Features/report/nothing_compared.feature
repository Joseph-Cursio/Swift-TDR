Feature: When there is nothing to compare

  TD-Review runs the tests on the old code and on the new, and compares. Sometimes it can't: one of the two doesn't build,
  too many tests failed before the pull request, or both are the same commit. Then no test counts as changed, and that
  is no good news. It means that TD-Review doesn't know.

  Rule: If one of the two commits doesn't build, the report says so first

    Background:
      Given Tests/LedgerTests/RatesTests.swift, the same at base and head, is:
        """swift
        import Ledger
        import Testing

        @Test func nothing() { #expect(euros(0) == 0) }
        """

    # No test is suspicious, because none could be judged.
    Scenario: New code that doesn't build is said first, with the compiler's error
      Given Sources/Ledger/Rates.swift at base is:
        """swift
        public func euros(_ dollars: Int) -> Int { dollars * 92 / 100 }
        """
      And Sources/Ledger/Rates.swift at head is:
        """swift
        public func euros(_ dollars: Int) -> Int { dollars * exchangeRate / 100 }
        """
      And the head revision does not build
      And the tests give:
        | test                  | R00  | R11         |
        | LedgerTests/nothing() | PASS | DNC(target) |
      When the pull request is judged
      Then the report has the lines:
        """
        1 indeterminate · held: 0; whether they execute the change: unknown
        """
      And in the report, "Head build failed" comes before "cannot find 'exchangeRate' in scope"
      And in the report, "cannot find 'exchangeRate' in scope" comes before "1 indeterminate"
      And the report does not mention "suspicious"

    # The test passes on the new code, and still nothing is known: there is no result to compare it with.
    Scenario: Old code that doesn't build is said first, and a test that passes now settles nothing
      Given Sources/Ledger/Rates.swift at base is:
        """swift
        public func euros(_ dollars: Int) -> Int { dollars * exchangeRate / 100 }
        """
      And Sources/Ledger/Rates.swift at head is:
        """swift
        public func euros(_ dollars: Int) -> Int { dollars * 93 / 100 }
        """
      And the base revision does not build
      And the tests give:
        | test                  | R00         | R11  |
        | LedgerTests/nothing() | DNC(target) | PASS |
      When the pull request is judged
      Then the report has the lines:
        """
        Base broken (B1): the base does not build; no change of outcome is counted
        1 indeterminate · held: 0; whether they execute the change: unknown
        """

  Rule: If more than a fifth of the tests fail on the old code, no test is compared

    In a package with three tests, one is enough (EX-13).

    # half() is the one that fails, and it has to be put right before TD-Review can say anything. Neither the report nor
    # the comment names it: all three tests are one entry, under the first test's name and with its results. Only --all
    # and the JSON have it. Should the first lines name the tests that fail?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/59
    @undecided
    Scenario: One failing test of three stops the comparison, and isn't named
      Given Sources/Ledger/Discount.swift at base is:
        """swift
        public func discounted(_ price: Int, percent: Int) -> Int { price - price * percent / 100 }
        """
      And Sources/Ledger/Discount.swift at head is:
        """swift
        public func discounted(_ price: Int, percent: Int) -> Int { price * (100 - percent) / 100 }
        """
      And Tests/LedgerTests/DiscountTests.swift, the same at base and head, is:
        """swift
        import Ledger
        import Testing

        @Test func fifth() { #expect(discounted(200, percent: 20) == 160) }
        @Test func half() { #expect(discounted(200, percent: 50) == 10) }
        @Test func quarter() { #expect(discounted(200, percent: 25) == 150) }
        """
      And the tests give:
        | test                  | R00    | R11    |
        | LedgerTests/fifth()   | PASS   | PASS   |
        | LedgerTests/half()    | FAIL@A | FAIL@A |
        | LedgerTests/quarter() | PASS   | PASS   |
      When the pull request is judged
      Then the headline mentions "Base broken (B1): 1 of 3 tests are red on the base (more than 20%)"
      And the report mentions "LedgerTests/fifth() +2 more  unchanged  PASS  ·    ·    PASS  ×3 1 of 3 tests are red"
      And the comment does not mention "half()"

  Rule: If both sides are the same, or neither could be run, only a line further down says so

    # `td-review pr` on the default branch, before the pull request was checked out. It builds and runs everything, and
    # opens as it does for a harmless change. The warning is below the list of what the run did. Should it come first?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/76
    @undecided
    Scenario: On the default branch, the report opens as for a harmless change
      Given Sources/Ledger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Ledger
        import Testing

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R11  |
        | LedgerTests/totals() | PASS | PASS |
      When the pull request is judged
      Then the headline says "0 of 1 tests change outcome between old and new code."
      And the headline does not mention "nothing was compared"
      And in the report, "Provenance:" comes before "warning: base and head are the same commit"

    # INFRA is a failure of the machine or the set-up, not of the code: a git submodule that couldn't be fetched, say.
    # The command exits with 3 (RP-8), but the first line is the one of a harmless change. Should it say that nothing
    # ran?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/76
    @undecided
    Scenario: If neither commit could be run, the report opens as for a harmless change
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
        | test                 | R00   | R11   |
        | LedgerTests/totals() | INFRA | INFRA |
      When the pull request is judged
      Then the report has the lines:
        """
        0 of 1 tests change outcome between old and new code.
        1 indeterminate · held: 0; whether they execute the change: unknown
        """
