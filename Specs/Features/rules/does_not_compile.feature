Feature: Tests that don't compile with the other commit's code

  To compare, revid also builds the new tests with the old code, and the old tests with the new code. Often some of them
  can't compile there: a test of a new function has nothing to call on the old code. revid then empties the whole file
  that doesn't compile and builds again (EX-4). The test at fault reads DNC(unit), "did not compile". The other tests of
  its file read DNC(collateral), as they were left out with it.

  Rule: When one test of a file doesn't compile with a commit's code, the file's other tests have no result there either

    Background:
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func label(_ cents: Int) -> String { "\(cents / 100).\(cents % 100)" }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func label(_ cents: Int) -> String {
            "\(cents / 100)." + (cents % 100 < 10 ? "0" : "") + "\(cents % 100)"
        }
        public func isZero(_ cents: Int) -> Bool { cents == 0 }
        """
      And Tests/LedgerTests/LabelTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func tens() { #expect(label(1250) == "12.50") }
        """

    # The pull request fixes label(), which wrote 12.05 as 12.5, and has a test that proves it. The report calls that
    # test Indeterminate and says that 0 tests change outcome, only because the test of isZero() is in the same file. It
    # doesn't say that two files would settle it. Should revid leave out the one test instead, or at least say so?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/77
    @undecided
    Scenario: The test of a fix is Indeterminate when its file also tests a new function
      Given Tests/LedgerTests/LabelTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func tens() { #expect(label(1250) == "12.50") }
        @Test func centsHaveTwoDigits() { #expect(label(1205) == "12.05") }
        @Test func nothingIsZero() { #expect(isZero(0)) }
        """
      And the tests give:
        | test                             | R00  | R01             | R11  |
        | LedgerTests/centsHaveTwoDigits() |      | DNC(collateral) | PASS |
        | LedgerTests/nothingIsZero()      |      | DNC(unit)       | PASS |
        | LedgerTests/tens()               | PASS |                 | PASS |
      When the pull request is judged
      Then the headline says "0 of 3 tests change outcome between old and new code."
      And the tests' findings are:
        | test                             | finding                            | level         |
        | LedgerTests/centsHaveTwoDigits() | Indeterminate: R01 DNC(collateral) | indeterminate |
        | LedgerTests/nothingIsZero()      | N2 New API covered                 | uninformative |
        | LedgerTests/tens()               | U1 Held                            | neutral       |

    Scenario: With the new function's test in another file, the test of the fix demonstrates it
      Given Tests/LedgerTests/LabelTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func tens() { #expect(label(1250) == "12.50") }
        @Test func centsHaveTwoDigits() { #expect(label(1205) == "12.05") }
        """
      And Tests/LedgerTests/ZeroTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func nothingIsZero() { #expect(isZero(0)) }
        """
      And the tests give:
        | test                             | R00  | R01       | R11  |
        | LedgerTests/centsHaveTwoDigits() |      | FAIL@A    | PASS |
        | LedgerTests/nothingIsZero()      |      | DNC(unit) | PASS |
        | LedgerTests/tens()               | PASS |           | PASS |
      When the pull request is judged
      Then the headline says "1 of 3 tests change outcome between old and new code (1 expected)."
      And the tests' findings are:
        | test                             | finding                | level         |
        | LedgerTests/centsHaveTwoDigits() | N1 Demonstrates change | expected      |
        | LedgerTests/nothingIsZero()      | N2 New API covered     | uninformative |
        | LedgerTests/tens()               | U1 Held                | neutral       |

  Rule: A test that compiles and passes with its own commit's code is never said not to compile there

    # The pull request adds a parameter and updates the helper that needs it, so at head the test compiles and passes.
    # Only the old helper doesn't compile with the new code. So the old tests can't be run on it, and the report says
    # just that (E144).
    Scenario: A test whose helper was updated with the code is Indeterminate, not broken
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public struct Ledger {
            public let opening: Int
            public init(opening: Int) { self.opening = opening }
        }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public struct Ledger {
            public let opening: Int
            public let currency: String
            public init(opening: Int, currency: String) { (self.opening, self.currency) = (opening, currency) }
        }
        """
      And Tests/LedgerTests/Samples.swift at base is:
        """swift
        import Ledger

        func makeLedger() -> Ledger { Ledger(opening: 3) }
        """
      And Tests/LedgerTests/Samples.swift at head is:
        """swift
        import Ledger

        func makeLedger() -> Ledger { Ledger(opening: 3, currency: "EUR") }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func opening() { #expect(makeLedger().opening == 3) }
        """
      And the tests give:
        | test                  | R00  | R01       | R10       | R11  |
        | LedgerTests/opening() | PASS | DNC(unit) | DNC(unit) | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                  | finding                                      | level         |
        | LedgerTests/opening() | Indeterminate: R01 DNC(unit) · R10 DNC(unit) | indeterminate |

    # The same change with a bug in it: the new initialiser loses the opening balance.
    Scenario: A test that fails at head is suspicious, though its old helper does not compile there
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public struct Ledger {
            public let opening: Int
            public init(opening: Int) { self.opening = opening }
        }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public struct Ledger {
            public let opening: Int
            public let currency: String
            public init(opening: Int, currency: String) { (self.opening, self.currency) = (0, currency) }
        }
        """
      And Tests/LedgerTests/Samples.swift at base is:
        """swift
        import Ledger

        func makeLedger() -> Ledger { Ledger(opening: 3) }
        """
      And Tests/LedgerTests/Samples.swift at head is:
        """swift
        import Ledger

        func makeLedger() -> Ledger { Ledger(opening: 3, currency: "EUR") }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func opening() { #expect(makeLedger().opening == 3) }
        """
      And the tests give:
        | test                  | R00  | R01       | R10       | R11    |
        | LedgerTests/opening() | PASS | DNC(unit) | DNC(unit) | FAIL@A |
      When the pull request is judged
      Then the tests' findings are:
        | test                  | finding                                               | level      |
        | LedgerTests/opening() | S6 Red at head; its old version doesn't compile there | suspicious |

    Scenario: A test that the pull request forgot to update is said not to compile at head
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public struct Ledger {
            public let opening: Int
            public init(opening: Int) { self.opening = opening }
        }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public struct Ledger {
            public let opening: Int
            public let currency: String
            public init(opening: Int, currency: String) { (self.opening, self.currency) = (opening, currency) }
        }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func opening() { #expect(Ledger(opening: 3).opening == 3) }
        """
      And the tests give:
        | test                  | R00  | R11       |
        | LedgerTests/opening() | PASS | DNC(unit) |
      When the pull request is judged
      Then the tests' findings are:
        | test                  | finding                                      | level      |
        | LedgerTests/opening() | U8 Unchanged test no longer compiles at head | suspicious |
