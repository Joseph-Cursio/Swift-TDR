Feature: Where to look first

  The report lists the changed production code piece by piece, with the tests that name what changed there (WL-4).
  Changes with six or fewer unchanged lines between them are one piece. A test is matched by the names in its code
  (WL-1): the report says that a test mentions the changed function, and not that it ran the changed line.

  Rule: Each piece of changed code has an entry, and the one with the most serious finding comes first

    Background:
      Given Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        @Test func labels() { #expect(label(3) == "EUR 3") }
        """

    # total() changed and its test still passes. label() changed and its test now fails. No test names largest().
    Scenario: One change breaks a test, one doesn't, and no test names the third
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int {
            values.reduce(0, +)
        }

        // The label is
        // printed on
        // the invoice,
        // so it has
        // the currency.
        public func label(_ value: Int) -> String {
            "EUR \(value)"
        }

        // The largest
        // value is what
        // the limit is
        // checked
        // against.
        public func largest(_ values: [Int]) -> Int? {
            values.max()
        }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int {
            values.reduce(into: 0) { $0 += $1 }
        }

        // The label is
        // printed on
        // the invoice,
        // so it has
        // the currency.
        public func label(_ value: Int) -> String {
            "\(value) EUR"
        }

        // The largest
        // value is what
        // the limit is
        // checked
        // against.
        public func largest(_ values: [Int]) -> Int? {
            values.sorted().last
        }
        """
      And the tests give:
        | test                 | R00  | R11    |
        | LedgerTests/totals() | PASS | PASS   |
        | LedgerTests/labels() | PASS | FAIL@A |
      When the pull request is judged
      Then the report shows where to look:
        """
        Ledger.swift:11-11  label(_:)
          behavior  suspicious  U2 LedgerTests/labels() (repeated)  PASS → FAIL@A  [static]
        Ledger.swift:2-2  total(_:)
          behavior  neutral     1 row links it (--all lists them)
        Ledger.swift:20-20  largest(_:)
          behavior  no test row links it
        """

    # Three unchanged lines lie between the two changes, so they are one piece. No test names largest(), and the report
    # doesn't say so: the test it counts names label(). A reviewer may take largest() for tested. Should each changed
    # function have its own line?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/74
    @undecided
    Scenario: Two functions changed close together, and only one has a test
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }

        public func label(_ value: Int) -> String {
            "EUR \(value)"
        }

        public func largest(_ values: [Int]) -> Int? {
            values.max()
        }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }

        public func label(_ value: Int) -> String {
            "EUR " + String(value)
        }

        public func largest(_ values: [Int]) -> Int? {
            values.sorted().last
        }
        """
      And the tests give:
        | test                 | R00  | R11  |
        | LedgerTests/totals() | PASS | PASS |
        | LedgerTests/labels() | PASS | PASS |
      When the pull request is judged
      Then the report shows where to look:
        """
        Ledger.swift:4-8  label(_:), largest(_:)
          behavior  neutral  1 row links it (--all lists them)
        """

    # The entry says "behavior", though a comment can't change what the code does, and reads like that of untested code.
    # Should a piece with nothing but comments be left out, or marked as one?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/74
    @undecided
    Scenario: A changed comment is listed like code that no test names
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        /// The sum.
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        public func label(_ value: Int) -> String { "EUR \(value)" }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        /// The sum of the values.
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        public func label(_ value: Int) -> String { "EUR \(value)" }
        """
      And the tests give:
        | test                 | R00  | R11  |
        | LedgerTests/totals() | PASS | PASS |
        | LedgerTests/labels() | PASS | PASS |
      When the pull request is judged
      Then the report shows where to look:
        """
        Ledger.swift:1-1
          behavior  no test row links it
        """

  Rule: A test is matched by the names in its own code and in the test helpers it calls

    Scenario: The test calls a helper that calls the changed function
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

        func expectTotal(_ values: [Int], _ sum: Int) { #expect(total(values) == sum) }
        @Test func totals() { expectTotal([1, 2], 3) }
        """
      And the tests give:
        | test                 | R00  | R11           |
        | LedgerTests/totals() | PASS | FAIL(outside) |
      When the pull request is judged
      Then the report shows where to look:
        """
        Ledger.swift:1-1  total(_:)
          behavior  suspicious  U2 LedgerTests/totals() (repeated)  PASS → FAIL(outside)  [static]
        """

    # total() calls the changed round(), and the test names only total(). It fails because of the change, and the report
    # says that no test has to do with it. Should it say that a test can reach the code without naming it?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/74
    @undecided
    Scenario: The test calls a function that calls the changed one
      Given Sources/Ledger/Rounding.swift at base is:
        """swift
        func round(_ value: Int) -> Int { value }
        """
      And Sources/Ledger/Rounding.swift at head is:
        """swift
        func round(_ value: Int) -> Int { value + 1 }
        """
      And Sources/Ledger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { round(values.reduce(0, +)) }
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
      When the pull request is judged
      Then the report shows where to look:
        """
        Rounding.swift:1-1  round(_:)
          behavior  no test row links it
        """

    # Removing a test that would fail is less serious if a new test shows the same changed code at work: X1r "Replaced;
    # confirm intent". Both tests here go through total(), and neither names the changed rounded(). So revid sees no tie
    # between them, and the author who replaced a test properly gets the harshest finding. Should it say so with less
    # certainty?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/74
    @undecided
    Scenario: A test is replaced, and neither the old nor the new one names the changed function
      Given Sources/Ledger/Rounding.swift at base is:
        """swift
        func rounded(_ value: Int) -> Int { value }
        """
      And Sources/Ledger/Rounding.swift at head is:
        """swift
        func rounded(_ value: Int) -> Int { value / 5 * 5 }
        """
      And Sources/Ledger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { rounded(values.reduce(0, +)) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func roundsDownToFive() { #expect(total([3, 4]) == 5) }
        """
      And the tests give:
        | test                           | R00  | R01    | R10    | R11  |
        | LedgerTests/totals()           | PASS |        | FAIL@A |      |
        | LedgerTests/roundsDownToFive() |      | FAIL@A |        | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                           | finding                                | level           |
        | LedgerTests/roundsDownToFive() | N1 Demonstrates change                 | expected        |
        | LedgerTests/totals()           | X1 Deleted (silenced) instead of fixed | most-suspicious |

  Rule: With no changed production code there is nowhere to look

    Scenario: If only a test changed, there are no production hunks
      Given Sources/Ledger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func totals() { #expect(total([1, 2, 3]) == 6) }
        """
      And the tests give:
        | test                 | R00  | R01  | R10  | R11  |
        | LedgerTests/totals() | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the report shows where to look:
        """
          no production hunks
        """
