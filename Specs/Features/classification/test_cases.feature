Feature: The cases of a test with arguments

  A test with `arguments:` runs once for each value in its list, and each run is a case. revid gives all cases of a test
  one row. An edit to a list that is written out in `arguments:` is an edit to the test's input, and the report says how
  many cases came or went (ID-4). It counts them by reading the list, so it can't say how a single case fared. A list
  that the test only names, such as a `static let`, counts as test support instead (rules/expected_values). While every
  test still passes, the report names the file of such a list, but not that cases came or went (rules/shared_test_code).

  Rule: When both lists pass on both codes, an edit that takes a case away, or that revid can't count, is suspicious

    No result shows whether the test still checks as much as it did.

    Background:
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func isFree(_ order: Int) -> Bool { order >= 50 }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func isFree(_ order: Int) -> Bool { !(order < 50) }
        """
      And Tests/LedgerTests/ShippingTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [50, 51, 99]) func freeShipping(order: Int) { #expect(isFree(order)) }
        """

    Scenario Outline: With its cases changed from [50, 51, 99] to <list>, a test reads as possibly weakened
      Given Tests/LedgerTests/ShippingTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: <list>) func freeShipping(order: Int) { #expect(isFree(order)) }
        """
      And the tests give:
        | test                             | R00  | R01  | R10  | R11  |
        | LedgerTests/freeShipping(order:) | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding                      | level      |
        | LedgerTests/freeShipping(order:) | M2 Possibly weakened (input) | suspicious |
      And the report mentions "M2 Possibly weakened (input) · <count>"

      Examples: Cases went
        | list         | count                            |
        | [51, 99]     | 1 case removed (static)          |
        | [51, 60, 99] | 1 case added, 1 removed (static) |

      Examples: The new list is not written out, so revid can't count
        | list    | count                  |
        | 50...99 | case delta: not static |

    # More cases can't weaken a test, and the report itself says that none was removed. Still an author who only adds
    # cases is told "Possibly weakened". Should added cases read like a stricter assertion, "Tightened, not exercised"?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/58
    @undecided
    Scenario: A test that only gains cases reads as possibly weakened
      Given Tests/LedgerTests/ShippingTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [50, 51, 75, 99, 1000]) func freeShipping(order: Int) { #expect(isFree(order)) }
        """
      And the tests give:
        | test                             | R00  | R01  | R10  | R11  |
        | LedgerTests/freeShipping(order:) | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding                      | level      |
        | LedgerTests/freeShipping(order:) | M2 Possibly weakened (input) | suspicious |
      And the report mentions "M2 Possibly weakened (input) · 2 cases added (static)"

  Rule: When the old and the new list give different results, the results decide

    Background:
      Given Tests/LedgerTests/ShippingTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [51, 99]) func freeShipping(order: Int) { #expect(isFree(order)) }
        """

    Scenario: An added case that fails without the change strengthens the test
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func isFree(_ order: Int) -> Bool { order > 50 }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func isFree(_ order: Int) -> Bool { order >= 50 }
        """
      And Tests/LedgerTests/ShippingTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [50, 51, 99]) func freeShipping(order: Int) { #expect(isFree(order)) }
        """
      And the tests give:
        | test                             | R00  | R01    | R10  | R11  |
        | LedgerTests/freeShipping(order:) | PASS | FAIL@A | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding         | level    |
        | LedgerTests/freeShipping(order:) | M5 Strengthened | expected |

    Scenario: Removing the case that would fail now reads as loosening the test
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func isFree(_ order: Int) -> Bool { order > 50 }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func isFree(_ order: Int) -> Bool { order > 60 }
        """
      And Tests/LedgerTests/ShippingTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [99]) func freeShipping(order: Int) { #expect(isFree(order)) }
        """
      And the tests give:
        | test                             | R00  | R01  | R10    | R11  |
        | LedgerTests/freeShipping(order:) | PASS | PASS | FAIL@A | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding             | level      |
        | LedgerTests/freeShipping(order:) | M4 Loosened to pass | suspicious |
