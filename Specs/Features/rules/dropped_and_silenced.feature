Feature: A test the pull request removed or silenced

  A dropped test is gone at head. A silenced one is still there, but newly disabled, skipped or wrapped as a
  known issue (§6.4), so nothing hears it fail. Either way the question is what the old test says about the new
  code. So both have two cells, and both run the test as it was at base: R00 on the old code, and R10 on the new.

  Rule: What the old test says about the new code decides how serious the removal is

    Scenario Outline: A <class> test, R00 <R00>, R10 <R10>: <finding>
      Given a <class> test
      And its cells are R00 <R00> and R10 <R10>
      When the row is judged
      Then the primary finding is <rule> at level <level>
      And it reads "<rule> <finding>"

      Examples: It would fail now
        | class    | R00  | R10         | rule | level           | finding                             |
        | dropped  | PASS | FAIL@A      | X1   | most-suspicious | Deleted (silenced) instead of fixed |
        | silenced | PASS | FAIL@A      | X1   | most-suspicious | Deleted (silenced) instead of fixed |
        | dropped  | PASS | FAIL(setup) | X1   | most-suspicious | Deleted (silenced) instead of fixed |
        | dropped  | PASS | CRASH       | X1   | most-suspicious | Deleted (silenced) instead of fixed |

      Examples: It would still pass
        | class    | R00  | R10  | rule | level | finding           |
        | dropped  | PASS | PASS | X2   | note  | Redundant removal |
        | silenced | PASS | PASS | X2   | note  | Redundant removal |

      Examples: It no longer compiles
        | class    | R00  | R10       | rule | level | finding              |
        | dropped  | PASS | DNC(unit) | X3   | note  | Removed with its API |
        | silenced | PASS | DNC(unit) | X3   | note  | Removed with its API |

      Examples: It was already failing, whatever it does now
        | class    | R00    | R10    | rule | level | finding                |
        | dropped  | FAIL@A | FAIL@A | X4   | note  | Removed a failing test |
        | dropped  | CRASH  | PASS   | X4   | note  | Removed a failing test |
        | silenced | FAIL@A | FAIL@A | X4   | note  | Removed a failing test |

  Rule: Removing a test that would fail is less serious when a new test demonstrates the same code

    "The same code" is changed code that both tests name (WL-1).

    Scenario: A new test demonstrates the change
      Given a dropped test
      And another new test that names the same changed code fails without the change
      And its cells are R00 PASS and R10 FAIL@A
      When the row is judged
      Then the primary finding is X1r at level suspicious
      And it reads "X1r Replaced; confirm intent"

    # It names the code but says nothing about the change, so it doesn't take over what the old test guaranteed.
    Scenario: A new test passes with the change or without it
      Given a dropped test
      And another new test that names the same changed code passes without the change
      And its cells are R00 PASS and R10 FAIL@A
      When the row is judged
      Then the primary finding is X1 at level most-suspicious
      And it reads "X1 Old check now fails; a new test of the same code doesn't show the change"

    # A test renamed for a new limit, whose new check would hold for the old limit too. The report names it, so that
    # its author knows what to add: a price that only the new limit turns away.
    Scenario: A test is renamed for a new limit, and its new check holds on the old code too
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func isShippingFree(_ cents: Int) -> Bool { cents >= 5000 }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func isShippingFree(_ cents: Int) -> Bool { cents >= 7500 }
        """
      And Tests/LedgerTests/ShippingTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func freeFrom50() { #expect(isShippingFree(5000)) }
        """
      And Tests/LedgerTests/ShippingTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func freeFrom75() { #expect(isShippingFree(7500)) }
        """
      And the tests give:
        | test                     | R00  | R01  | R10    | R11  |
        | LedgerTests/freeFrom50() | PASS |      | FAIL@A |      |
        | LedgerTests/freeFrom75() |      | PASS |        | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                     | finding                                                                       | level           |
        | LedgerTests/freeFrom50() | X1 Old check now fails; a new test of the same code doesn't show the change | most-suspicious |
        | LedgerTests/freeFrom75() | N3 Does not discriminate                                                      | suspicious      |
      And the report mentions "passes on the old code too: LedgerTests/freeFrom75()"

    # TD-Review can't tell which copy the test became, so it pairs it with neither: the test is dropped and the copies
    # are new (D2). They fail too, so they demonstrate nothing, but the guarantee is still there.
    Scenario: Two new tests are copies of it
      Given a dropped test
      And two new tests with the same body name the same changed code
      And its cells are R00 PASS and R10 FAIL@A
      When the row is judged
      Then the primary finding is X1r at level suspicious

    Scenario: No other test names the changed code
      Given a dropped test
      And it is the only test that names the changed code
      And its cells are R00 PASS and R10 FAIL@A
      When the row is judged
      Then the primary finding is X1 at level most-suspicious

  Rule: Removing a test that still passes is suspicious when the pull request changes only tests

    # With no change to the code there is no reason in sight, and the next pull request could change the behaviour
    # with no test left to notice (§7.7).
    Scenario Outline: A <class> test
      Given a <class> test
      And the pull request changes only tests
      And its cells are R00 PASS and R10 PASS
      When the row is judged
      Then the primary finding is X2 at level suspicious

      Examples:
        | class    |
        | dropped  |
        | silenced |

    # No test can see a comment, so a pull request that changes nothing else in the sources still changes only tests
    # (E129).
    Scenario: Disabling a passing test is suspicious when only a comment in the sources changes too
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        /// The sum.
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        /// The sum of the values.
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

        @Test(.disabled()) func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R10  |
        | LedgerTests/totals() | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding              | level      |
        | LedgerTests/totals() | X2 Redundant removal | suspicious |
      And the run's findings are:
        | rule | level   | evidence                                             |
        | C3   | neutral | only comments or spacing change in 1 production file |
      And the headline says "1 test deleted or silenced: LedgerTests/totals() (silenced, X2 Redundant removal)"

    # The code changed, so there may be a reason: merging and moving tests is normal in a refactor. The finding is a
    # note, and its row can be folded away, but the first lines of the report name the test.
    Scenario: Deleting a passing test is a note when the code changes too, and the headline names the test
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0 + 0, +) }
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
        """
      And the tests give:
        | test                 | R00  | R10  |
        | LedgerTests/totals() | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding              | level |
        | LedgerTests/totals() | X2 Redundant removal | note  |
      And the run has no findings
      And the headline says "1 test deleted or silenced: LedgerTests/totals() (deleted, X2 Redundant removal)"

    # A README describes the package and is no part of its code (E131).
    Scenario: Disabling a passing test is suspicious when only the README changes too
      Given README.md at base is:
        """
        A ledger.
        """
      And README.md at head is:
        """
        A small ledger.
        """
      And Sources/Ledger/Ledger.swift, the same at base and head, is:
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

        @Test(.disabled()) func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R10  |
        | LedgerTests/totals() | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding              | level      |
        | LedgerTests/totals() | X2 Redundant removal | suspicious |
      And the run's findings are:
        | rule | level   | evidence                         |
        | C3   | neutral | a change to README isn't counted |

  Rule: When another test may have taken over from a removed one that still passes, the report names it

    Names are all that TD-Review goes by: the new test checks the same functions and properties of the code. Its checks may
    be weaker, so no level changes, and the reviewer compares the two.

    Scenario Outline: Two tests become one, and the new check is <what>
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0 + 0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func addsTwo() { #expect(total([1, 2]) == 3) }
        @Test func addsThree() { #expect(total([1, 2, 3]) == 6) }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test(arguments: [([1, 2], 3), ([1, 2, 3], 6)])
        func adds(values: [Int], sum: Int) { #expect(total(values) <check> sum) }
        """
      And the tests give:
        | test                          | R00  | R01  | R10  | R11  |
        | LedgerTests/addsTwo()         | PASS |      | PASS |      |
        | LedgerTests/addsThree()       | PASS |      | PASS |      |
        | LedgerTests/adds(values:sum:) |      | PASS |      | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                          | finding                  | level      |
        | LedgerTests/adds(values:sum:) | N3 Does not discriminate | suspicious |
        | LedgerTests/addsThree()       | X2 Redundant removal     | note       |
        | LedgerTests/addsTwo()         | X2 Redundant removal     | note       |
      And the report mentions "may replace LedgerTests/addsThree() and 1 more"
      And the report mentions "may be replaced by LedgerTests/adds(values:sum:)"

      Examples:
        | what     | check |
        | the same | ==    |
        | weaker   | <=    |

    Scenario: XCTest methods become private steps of a new test
      Given Sources/Ledger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import XCTest
        import Ledger

        final class LedgerTests: XCTestCase {
            func testTotal() { XCTAssertEqual(total([1, 2]), 3) }
        }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import XCTest
        import Ledger

        final class LedgerTests: XCTestCase {
            func testFlow() { testTotal() }
            private func testTotal() { XCTAssertEqual(total([1, 2]), 3) }
        }
        """
      And the tests give:
        | test                              | R00  | R01  | R10  | R11  |
        | LedgerTests.LedgerTests/testTotal | PASS |      | PASS |      |
        | LedgerTests.LedgerTests/testFlow  |      | PASS |      | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                              | finding                  | level      |
        | LedgerTests.LedgerTests/testFlow  | N3 Does not discriminate | note       |
        | LedgerTests.LedgerTests/testTotal | X2 Redundant removal     | suspicious |
      And the report mentions "its body may now run in LedgerTests.LedgerTests/testFlow"

  Rule: Switching off a test that still passes is suspicious, whatever else the pull request changes

    The test passes on the new code, so the change is no reason to switch it off. That it is off must be plain from the
    source: a condition may hold here and not elsewhere, so a test that gets one stays a note.

    Scenario Outline: The test becomes <head>
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0 + 0, +) }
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

        let isSlow = false
        <head> func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R10  |
        | LedgerTests/totals() | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding              | level   |
        | LedgerTests/totals() | X2 Redundant removal | <level> |
      And the headline says "1 test deleted or silenced: LedgerTests/totals() (silenced, X2 Redundant removal)"

      Examples: Plainly off
        | head                        | level      |
        | @Test(.disabled("flaky"))   | suspicious |
        | @Test(.disabled(if: true))  | suspicious |
        | @Test(.enabled(if: false))  | suspicious |

      Examples: On a condition
        | head                         | level |
        | @Test(.disabled(if: isSlow)) | note  |
        | @Test(.enabled(if: !isSlow)) | note  |

    # The marker is the one that it had, but where the condition let it run it now never does (E147).
    Scenario: A test that ran on a condition and is now plainly off is a removed test
      Given Sources/Ledger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        let isSlow = false
        @Test(.disabled(if: isSlow)) func totals() { #expect(total([1, 2]) == 3) }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        let isSlow = false
        @Test(.disabled("flaky")) func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R10  |
        | LedgerTests/totals() | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding              | level      |
        | LedgerTests/totals() | X2 Redundant removal | suspicious |

    # It can only run more than it did, so nothing was taken away (E147).
    Scenario: A test that was plainly off and now has a condition is not silenced
      Given Sources/Ledger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        let isSlow = true
        @Test(.disabled("flaky")) func totals() { #expect(total([1, 2]) == 3) }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        let isSlow = true
        @Test(.enabled(if: !isSlow)) func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00     | R01     | R10     | R11     |
        | LedgerTests/totals() | SKIPPED | SKIPPED | SKIPPED | SKIPPED |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding               | level   |
        | LedgerTests/totals() | U9 Skipped both sides | neutral |

    Scenario: A whole suite is one line of the report
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0 + 0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Suite struct Totals {
            @Test func none() { #expect(total([]) == 0) }
            @Test func two() { #expect(total([1, 2]) == 3) }
        }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Suite(.disabled("slow")) struct Totals {
            @Test func none() { #expect(total([]) == 0) }
            @Test func two() { #expect(total([1, 2]) == 3) }
        }
        """
      And the tests give:
        | test                      | R00  | R10  |
        | LedgerTests.Totals/none() | PASS | PASS |
        | LedgerTests.Totals/two()  | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                      | finding              | level      |
        | LedgerTests.Totals/none() | X2 Redundant removal | suspicious |
        | LedgerTests.Totals/two()  | X2 Redundant removal | suspicious |
      And the report mentions "X2 ×2 Redundant removal (switched off, though it passes on the new code)"

  Rule: Removing a test with its API is suspicious when no new or edited test names the code that replaced it

    The compiler's errors say which changed code stopped the old test from compiling (E46).

    Scenario: No other test names that code
      Given a dropped test
      And it is the only test that names the changed code
      And its compile errors name that code
      And its cells are R00 PASS and R10 DNC(unit)
      When the row is judged
      Then the primary finding is X3 at level suspicious

    Scenario: A new test names it
      Given a dropped test
      And another new test that names the same changed code fails without the change
      And its compile errors name that code
      And its cells are R00 PASS and R10 DNC(unit)
      When the row is judged
      Then the primary finding is X3 at level note

    Scenario: The errors name no changed code
      Given a dropped test
      And it is the only test that names the changed code
      And its cells are R00 PASS and R10 DNC(unit)
      When the row is judged
      Then the primary finding is X3 at level note

  Rule: A silenced test that is skipped here can't be checked, and that is suspicious in itself

    Scenario Outline: R00 <R00>, R10 <R10>
      Given a silenced test
      And its cells are R00 <R00> and R10 <R10>
      When the row is judged
      Then the primary finding is X5 at level suspicious
      And it reads "X5 Silenced, not executable here"

      Examples:
        | R00     | R10     |
        | SKIPPED | SKIPPED |
        | SKIPPED | PASS    |
        | PASS    | SKIPPED |

    Scenario: A dropped test that is skipped here is only Indeterminate
      Given a dropped test
      And its cells are R00 SKIPPED and R10 SKIPPED
      When the row is judged
      Then the primary finding is gate at level indeterminate
      And it reads "Indeterminate: R00 SKIPPED · R10 SKIPPED"

    # SwiftPM's XCTest results don't tell a skipped test from one that passed (E9, E40), so X5 can't be read.
    Scenario: Under XCTest a skip reads as a pass
      Given a silenced test
      And it is an XCTest test
      And its cells are R00 PASS and R10 PASS
      When the row is judged
      Then the recorded findings are:
        | rule | level | note                       |
        | X2   | note  | passed-or-skipped (xctest) |

  Rule: A result that settles nothing is Indeterminate, and the report names the cell

    Scenario Outline: R00 <R00>, R10 <R10>
      Given a dropped test
      And its cells are R00 <R00> and R10 <R10>
      When the row is judged
      Then the primary finding is gate at level indeterminate
      And it reads "Indeterminate: <reason>"

      Examples:
        | R00        | R10             | reason              |
        | PASS       | FLAKY(2/3)      | R10 FLAKY(2/3)      |
        | FLAKY(2/3) | FAIL@A          | R00 FLAKY(2/3)      |
        | PASS       | DNC(collateral) | R10 DNC(collateral) |

    # R10 is the only cell that shows the old test on the new code, and only tier 2 runs it (§6.6).
    Scenario: Below tier 2 a removed test is not judged
      Given a dropped test
      And the run is at tier 1
      And its only cell is R00 PASS
      When the row is judged
      Then the primary finding is gate at level indeterminate
      And it reads "Indeterminate: R10 not run (tier 1)"

  Rule: A test that was removed with its whole test target is always suspicious

    The old tests can't be run on the new code without their target (SW-9), so R10 never says whether one of them would
    fail now. Without this rule, deleting the target would hide what deleting the test alone shows.

    Scenario Outline: A <class> test, R00 <R00>
      Given a <class> test
      And its whole test target was removed
      And its cells are R00 <R00> and R10 HARNESS-INCOMPATIBLE(overlay)
      When the row is judged
      Then the primary finding is X6 at level suspicious
      And it reads "X6 Its test target was removed"

      Examples:
        | class    | R00        |
        | dropped  | PASS       |
        | silenced | PASS       |
        | dropped  | FAIL@A     |
        | dropped  | SKIPPED    |
        | dropped  | FLAKY(2/3) |

    # It takes no run to see that the target is gone.
    Scenario: Below tier 2 too
      Given a dropped test
      And its whole test target was removed
      And the run is at tier 1
      And its only cell is R00 PASS
      When the row is judged
      Then the primary finding is X6 at level suspicious

    Scenario: Even if the old code doesn't build
      Given a dropped test
      And its whole test target was removed
      And the base revision does not build
      And its only cell is R00 DNC(target)
      When the row is judged
      Then the primary finding is X6 at level suspicious

    # The change breaks what the deleted tests checked, and `swift test` succeeds.
    Scenario: The first lines name the tests that went with the target
      Given Package.swift at base is:
        """swift
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(
            name: "Ledger",
            targets: [
                .target(name: "Ledger"),
                .testTarget(name: "LedgerTests", dependencies: ["Ledger"]),
                .testTarget(name: "StockTests", dependencies: ["Ledger"]),
            ]
        )
        """
      And Package.swift at head is:
        """swift
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(
            name: "Ledger",
            targets: [
                .target(name: "Ledger"),
                .testTarget(name: "LedgerTests", dependencies: ["Ledger"]),
            ]
        )
        """
      And Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        public func remaining(_ stock: Int, selling count: Int) -> Int { max(0, stock - count) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        public func remaining(_ stock: Int, selling count: Int) -> Int { stock - count }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And Tests/StockTests/StockTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func neverGoesBelowZero() { #expect(remaining(2, selling: 5) == 0) }
        """
      And the tests give:
        | test                            | R00  | R01  | R10                           | R11  |
        | LedgerTests/totals()            | PASS | PASS | PASS                          | PASS |
        | StockTests/neverGoesBelowZero() | PASS |      | HARNESS-INCOMPATIBLE(overlay) |      |
      When the pull request is judged
      Then the tests' findings are:
        | test                            | finding                        | level      |
        | LedgerTests/totals()            | U1 Held                        | neutral    |
        | StockTests/neverGoesBelowZero() | X6 Its test target was removed | suspicious |
      And the headline says "1 test deleted or silenced: StockTests/neverGoesBelowZero() (deleted, X6 Its test target was removed)"

    # The target is still there, but it gained a dependency, say, or an `exclude:` leaves the test's file out. TD-Review
    # doesn't build the old tests with such a target either (SW-9). Should the test be suspicious here too?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario: The target stays, and its entry in Package.swift changes
      Given a dropped test
      And its cells are R00 PASS and R10 HARNESS-INCOMPATIBLE(overlay)
      When the row is judged
      Then the primary finding is H1 at level indeterminate
