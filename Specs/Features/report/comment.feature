Feature: The report as a pull request comment

  `revid pr --format markdown` writes the report as a comment for GitHub (RP-4). It has the same findings as the report
  in the terminal, with the long parts folded away. For the worst findings it also says why each was flagged and why it
  may be harmless.

  Rule: The worst findings come with a reason to doubt them

    Scenario: A test that isn't in the pull request starts to fail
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
        import Testing
        import Ledger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R11    |
        | LedgerTests/totals() | PASS | FAIL@A |
      And the failures are:
        | test                 | cell | message                                | place                                    |
        | LedgerTests/totals() | R11  | Expectation failed: total([1, 2]) == 3 | Tests/LedgerTests/LedgerTests.swift:4:23 |
      When the pull request is judged
      Then the comment has the lines:
        """
        **Why flagged:** Same spec, different result\
        Evidence: R00 PASS · R11 FAIL@A\
        R11: `Expectation failed: total([1, 2]) == 3` at `Tests/LedgerTests/LedgerTests.swift:4:23`\
        **Why this might be benign:** An intended change whose test was not updated
        """
      And in the comment, "Why flagged" comes before "Provenance"

  Rule: Tests that start to fail with the same message share one line of the table

    # Here a helper that they all call fails. Tests that fail at checks of their own, each with another message, have a
    # line each, also when one change broke them all (NZ-1). The first lines name up to three tests that fail, whatever
    # they share.
    Scenario: Three tests that fail in the same helper share one line
      Given Sources/Ledger/Currency.swift at base is:
        """swift
        public func label(_ amount: Int, _ currency: String) -> String { "\(currency) \(amount)" }
        """
      And Sources/Ledger/Currency.swift at head is:
        """swift
        public func label(_ amount: Int, _ currency: String) -> String { "\(amount) \(currency)" }
        """
      And Tests/LedgerTests/CurrencyTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        func expectLabel(_ currency: String) { #expect(label(3, currency) == "\(currency) 3") }
        @Test func dollars() { expectLabel("USD") }
        @Test func euros() { expectLabel("EUR") }
        @Test func pounds() { expectLabel("GBP") }
        """
      And the tests give:
        | test                  | R00  | R11           |
        | LedgerTests/dollars() | PASS | FAIL(outside) |
        | LedgerTests/euros()   | PASS | FAIL(outside) |
        | LedgerTests/pounds()  | PASS | FAIL(outside) |
      And the failures are:
        | test                  | cell | message                                                   |
        | LedgerTests/dollars() | R11  | Expectation failed: label(3, currency) == "\(currency) 3" |
        | LedgerTests/euros()   | R11  | Expectation failed: label(3, currency) == "\(currency) 3" |
        | LedgerTests/pounds()  | R11  | Expectation failed: label(3, currency) == "\(currency) 3" |
      When the pull request is judged
      Then the comment mentions "| SUSPICIOUS | `LedgerTests/dollars() (repeated)` +2 more |"
      And the comment mentions "**U2 ×3 Regression**"
      And the comment does not mention "euros() (repeated)"
      And the headline says "3 tests fail on the new code: LedgerTests/dollars(), LedgerTests/euros(), LedgerTests/pounds()"

  Rule: A test's name is written as code, so it can't notify anybody or bring its own HTML

    # A Swift test's name can be any text between backticks, and it comes from the pull request.
    Scenario: A test is named after a GitHub user, with HTML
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
        import Testing
        import Ledger

        @Test func `@octocat <b>approved</b> | yes`() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                                            | R00  | R11    |
        | LedgerTests/`@octocat <b>approved</b> \| yes`() | PASS | FAIL@A |
      When the pull request is judged
      Then the comment mentions "@octocat"
      And the comment has no "@octocat" outside code
      And the comment has no "<b>approved" outside code
