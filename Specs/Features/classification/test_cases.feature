Feature: The cases of a test with arguments

  A test with `arguments:` runs once for each value in its list, and each run is a case. TD-Review gives all cases of a test
  one row. An edit to a list that is written out in `arguments:` is an edit to the test's input, and the report says how
  many cases came or went (ID-4). It counts them by reading the list, so it can't say how a single case fared. A list
  that the test only names, such as a `static let`, counts as test support instead (rules/expected_values). While every
  test still passes, the report names the file of such a list, but not that cases came or went (rules/shared_test_code).

  Rule: When both lists pass on both codes, an edit that takes a case away, or that TD-Review can't count, is suspicious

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

      Examples: The new list is not written out, so TD-Review can't count
        | list    | count                  |
        | 50...99 | case delta: not static |

  Rule: When every old case is still there and nothing else about the test changed, added cases tighten it

    Every old case runs with the same value, the same body, the same traits and the same test code, so the test checks at
    least what it did. TD-Review compares lists that are written out case by case: one list, two lists, or `zip` of two.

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

    Scenario: A test that only gains cases reads as tightened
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
        | test                             | finding                      | level   |
        | LedgerTests/freeShipping(order:) | M2s Tightened, not exercised | neutral |
      And the report mentions "M2s Tightened, not exercised · 2 cases added (static)"

    Scenario: The same cases in another order are a refactor
      Given Tests/LedgerTests/ShippingTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [99, 50, 51]) func freeShipping(order: Int) { #expect(isFree(order)) }
        """
      And the tests give:
        | test                             | R00  | R01  | R10  | R11  |
        | LedgerTests/freeShipping(order:) | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding          | level   |
        | LedgerTests/freeShipping(order:) | M1 Test refactor | neutral |

    # Each of these can make a test that gained a case check nothing.
    Scenario Outline: A case is added, and <what>, so the test still reads as possibly weakened
      Given Tests/LedgerTests/ShippingTests.swift at head is:
        """swift
        import Testing
        import <module>

        <test>
        """
      And the tests give:
        | test                             | R00  | R01  | R10  | R11  |
        | LedgerTests/freeShipping(order:) | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding                         | level      |
        | LedgerTests/freeShipping(order:) | M2 Possibly weakened (<detail>) | suspicious |

      Examples:
        | what                            | detail  | module      | test                                                                                                |
        | its parameter has another type  | input   | Ledger      | @Test(arguments: [50, 51, 99, 75]) func freeShipping(order: Order) { #expect(isFree(order)) }       |
        | the test has a new trait        | input   | Ledger      | @Test(.skips, arguments: [50, 51, 99, 75]) func freeShipping(order: Int) { #expect(isFree(order)) } |
        | the test checks something else  | changed | Ledger      | @Test(arguments: [50, 51, 99, 75]) func freeShipping(order: Int) { #expect(isFree(order + 50)) }    |
        | its file imports a fake instead | input   | LedgerFakes | @Test(arguments: [50, 51, 99, 75]) func freeShipping(order: Int) { #expect(isFree(order)) }         |

  Rule: The same list means something else when the test's parameters change

    Background:
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func left(of total: Int, after paid: Int) -> Int { total - paid }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func left(of total: Int, after paid: Int) -> Int { -(paid - total) }
        """
      And Tests/LedgerTests/PaymentTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [(9, 4)]) func pays(_ total: Int, _ paid: Int) { #expect(left(of: total, after: paid) != 0) }
        """

    Scenario Outline: With the parameters (<parameters>) and the body's names <names>, it reads <class>
      Given Tests/LedgerTests/PaymentTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [(9, 4)]) func pays(<parameters>) { #expect(left(of: <names>) != 0) }
        """
      And the tests give:
        | test                   | R00  | R01  | R10  | R11  |
        | LedgerTests/pays(_:_:) | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                   | finding   | level   |
        | LedgerTests/pays(_:_:) | <finding> | <level> |

      Examples:
        | parameters                 | names              | class            | finding                      | level      |
        | _ paid: Int, _ total: Int  | total, after: paid | as another test  | M2 Possibly weakened (input) | suspicious |
        | _ total: Int, _ paid: Int8 | total, after: paid | as another test  | M2 Possibly weakened (input) | suspicious |
        | _ sum: Int, _ part: Int    | sum, after: part   | as the same test | M1 Test refactor             | neutral    |

  Rule: An added assertion doesn't make up for cases that went

    Scenario: Two of three cases go, and an assertion is added
      Given Tests/LedgerTests/ShippingTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [50, 51, 99]) func freeShipping(order: Int) { #expect(isFree(order)) }
        """
      And Tests/LedgerTests/ShippingTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [99]) func freeShipping(order: Int) { #expect(isFree(order)); #expect(Bool(true)) }
        """
      And the tests give:
        | test                             | R00  | R01  | R10  | R11  |
        | LedgerTests/freeShipping(order:) | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding                        | level      |
        | LedgerTests/freeShipping(order:) | M2 Possibly weakened (changed) | suspicious |
      And the report mentions "M2 Possibly weakened (changed) · 2 cases removed (static)"

    Scenario: The value in the test's body is replaced, and an assertion is added
      Given Tests/LedgerTests/ShippingTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func freeShipping() { #expect(isFree(50)) }
        """
      And Tests/LedgerTests/ShippingTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func freeShipping() { #expect(isFree(900)); #expect(Bool(true)) }
        """
      And the tests give:
        | test                       | R00  | R01  | R10  | R11  |
        | LedgerTests/freeShipping() | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                       | finding                        | level      |
        | LedgerTests/freeShipping() | M2 Possibly weakened (changed) | suspicious |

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
