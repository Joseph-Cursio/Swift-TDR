Feature: Tests that don't compile with the other commit's code

  To compare, TD-Review also builds the new tests with the old code, and the old tests with the new code. Often some of them
  can't compile there: a test of a new function has nothing to call on the old code. TD-Review then leaves that test out and
  builds again (EX-4, E145). It reads DNC(unit), "did not compile", and the other tests of its file run. Only when the
  error is outside the tests, as in a helper, is the whole file left out. Its other tests then read DNC(collateral).

  Rule: A test that doesn't compile with a commit's code costs no other test its result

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

    # The pull request fixes label(), which wrote 12.05 as 12.5, and has a test that proves it.
    Scenario: The test of a fix demonstrates it, though its file also tests a new function
      Given Tests/LedgerTests/LabelTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func tens() { #expect(label(1250) == "12.50") }
        @Test func centsHaveTwoDigits() { #expect(label(1205) == "12.05") }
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

    # The helper is the file's own, so it can't be left out without the tests that may need it. The report names the
    # error, and says that a file of its own would settle it. A new helper may change what tens() checks, so its new
    # version is run on the old code too (CL-2).
    Scenario: The test of a fix is Indeterminate when a helper in its file calls the new function
      Given Tests/LedgerTests/LabelTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func tens() { #expect(label(1250) == "12.50") }
        @Test func centsHaveTwoDigits() { #expect(label(1205) == "12.05") }
        func zero() -> Bool { isZero(0) }
        @Test func nothingIsZero() { #expect(zero()) }
        """
      And the tests give:
        | test                             | R00  | R01             | R10  | R11  |
        | LedgerTests/centsHaveTwoDigits() |      | DNC(collateral) |      | PASS |
        | LedgerTests/nothingIsZero()      |      | DNC(collateral) |      | PASS |
        | LedgerTests/tens()               | PASS | DNC(collateral) | PASS | PASS |
      When the pull request is judged
      Then the headline says "0 of 3 tests change outcome between old and new code."
      And the tests' findings are:
        | test                             | finding                            | level         |
        | LedgerTests/centsHaveTwoDigits() | Indeterminate: R01 DNC(collateral) | indeterminate |
        | LedgerTests/nothingIsZero()      | Indeterminate: R01 DNC(collateral) | indeterminate |
        | LedgerTests/tens()               | Indeterminate: R01 DNC(collateral) | indeterminate |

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
