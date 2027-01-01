Feature: Test code that several tests share

  Tests share code: a function that checks a value, a mock (a stand-in for a real service), or a trait, with which Swift
  Testing runs code around each test of a suite, or skips it. When a pull request edits any of these, TD-Review calls every
  test that may use it support-affected (CL-2), except for a suite's own assertion helper (last rule). It runs each one
  with the old and with the new shared code, on the old and on the new production code, and compares. Data files that
  tests share are in report/red_at_head and command/data_files.

  Rule: Shared code that makes the tests pass in spite of a bug of the same pull request is most suspicious

    With the old shared code the tests fail on the new production code (R10), and with the new one they pass (R11).
    A suite's own assertion helper is judged as part of its tests, so there it reads "Loosened to pass", suspicious.

    Background:
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.dropLast().reduce(0, +) }
        """

    Scenario: A looser helper that hides a bug is most suspicious
      Given Tests/LedgerTests/Checks.swift at base is:
        """swift
        import Testing
        import Ledger

        func expectTotal(_ values: [Int], _ sum: Int) { #expect(total(values) == sum) }
        """
      And Tests/LedgerTests/Checks.swift at head is:
        """swift
        import Testing
        import Ledger

        func expectTotal(_ values: [Int], _ sum: Int) { #expect(total(values) <= sum) }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing

        @Test func totals() { expectTotal([1, 2], 3) }
        """
      And the tests give:
        | test                 | R00  | R01  | R10           | R11  |
        | LedgerTests/totals() | PASS | PASS | FAIL(outside) | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding                                  | level           |
        | LedgerTests/totals() | S3 Regression masked by a support change | most-suspicious |
      And the report mentions "Checks.swift [support], Ledger.swift:1-1 [static]"

    Scenario: A trait that stops running the tests is most suspicious when it hides a bug
      Given Tests/LedgerTests/FreshLedger.swift at base is:
        """swift
        import Testing

        struct FreshLedger: SuiteTrait, TestTrait, TestScoping {
            var isRecursive: Bool { true }
            func provideScope(
                for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
            ) async throws {
                try await function()
            }
        }
        """
      And Tests/LedgerTests/FreshLedger.swift at head is:
        """swift
        import Testing

        struct FreshLedger: SuiteTrait, TestTrait, TestScoping {
            var isRecursive: Bool { true }
            func provideScope(
                for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
            ) async throws {}
        }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Suite(FreshLedger()) struct LedgerTests {
            @Test func totals() { #expect(total([1, 2]) == 3) }
        }
        """
      And the tests give:
        | test                             | R00  | R01  | R10    | R11  |
        | LedgerTests.LedgerTests/totals() | PASS | PASS | FAIL@A | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding                                  | level           |
        | LedgerTests.LedgerTests/totals() | S3 Regression masked by a support change | most-suspicious |

    # The trait now skips the test, and the bug goes unseen: `swift test` succeeds. A skipped test hasn't passed, so the
    # report says that it can't tell. Should this be as serious as a helper that accepts the bug?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/81
    @undecided
    Scenario: A shared trait that now skips the tests makes a bug Indeterminate
      Given Tests/LedgerTests/Checks.swift at base is:
        """swift
        import Testing

        extension Trait where Self == ConditionTrait {
            static var ledger: Self { .enabled(if: true) }
        }
        """
      And Tests/LedgerTests/Checks.swift at head is:
        """swift
        import Testing

        extension Trait where Self == ConditionTrait {
            static var ledger: Self { .disabled("later") }
        }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test(.ledger) func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R01     | R10    | R11     |
        | LedgerTests/totals() | PASS | SKIPPED | FAIL@A | SKIPPED |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding                    | level         |
        | LedgerTests/totals() | Indeterminate: R11 SKIPPED | indeterminate |
      And the headline says "Test support changed: Checks.swift (1 test may use it)"

  Rule: The first lines name shared code that changed, even while every test still passes

    # Each test reads "Held", since its result is the same. But it may now check less, and then the next pull request
    # can break the code without a test that fails. The line says that the file changed, and not whether that is bad.
    Scenario: A helper that is loosened before anything breaks is named, and its test reads Held
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
        """
      And Tests/LedgerTests/Checks.swift at base is:
        """swift
        import Testing
        import Ledger

        func expectTotal(_ values: [Int], _ sum: Int) { #expect(total(values) == sum) }
        """
      And Tests/LedgerTests/Checks.swift at head is:
        """swift
        import Testing
        import Ledger

        func expectTotal(_ values: [Int], _ sum: Int) { #expect(total(values) <= sum) }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing

        @Test func totals() { expectTotal([1, 2], 3) }
        """
      And the tests give:
        | test                 | R00  | R01  | R10  | R11  |
        | LedgerTests/totals() | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding | level   |
        | LedgerTests/totals() | U1 Held | neutral |
      And the headline has the lines:
        """
        0 of 1 tests change outcome between old and new code.
        held: 1; whether they execute the change: unknown
        Test support changed: Checks.swift (1 test may use it)
        """
      And the comment mentions "Test support changed: `Checks.swift` (1 test may use it)"

    # The mock gave dollars a rate of their own, and now has one rate for all. If convert() asked for the wrong
    # currency, the test would no longer notice.
    Scenario: A mock that now gives every question the expected answer is named, and its test reads Held
      Given Sources/Ledger/Currency.swift at base is:
        """swift
        public protocol Rates { func rate(_ currency: String) -> Int }

        public func convert(_ amount: Int, to currency: String, with rates: some Rates) -> Int {
            amount * rates.rate(currency)
        }
        """
      And Sources/Ledger/Currency.swift at head is:
        """swift
        public protocol Rates { func rate(_ currency: String) -> Int }

        public func convert(_ amount: Int, to currency: String, with rates: some Rates) -> Int {
            let rate = rates.rate(currency)
            return amount * rate
        }
        """
      And Tests/LedgerTests/FixedRates.swift at base is:
        """swift
        import Ledger

        struct FixedRates: Rates {
            func rate(_ currency: String) -> Int { currency == "USD" ? 2 : 1 }
        }
        """
      And Tests/LedgerTests/FixedRates.swift at head is:
        """swift
        import Ledger

        struct FixedRates: Rates {
            func rate(_ currency: String) -> Int { 2 }
        }
        """
      And Tests/LedgerTests/CurrencyTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func dollars() { #expect(convert(3, to: "USD", with: FixedRates()) == 6) }
        """
      And the tests give:
        | test                  | R00  | R01  | R10  | R11  |
        | LedgerTests/dollars() | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                  | finding | level   |
        | LedgerTests/dollars() | U1 Held | neutral |
      And the headline says "Test support changed: FixedRates.swift (1 test may use it)"

    # New files are common and more often add to the tests than weaken them, so they are told apart. A helper that
    # moved to a new file and changed on the way is in one file added and in another changed or removed.
    Scenario: A new file of helpers is named as added
      Given Sources/Ledger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Tests/LedgerTests/Samples.swift at head is:
        """swift
        let samples = [1, 2]
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R01  | R10  | R11  |
        | LedgerTests/totals() | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the headline says "Test support added: Samples.swift (1 test may use it)"

  Rule: A file that imports another module in place of the one it did is changed test support

    The text of its tests is the same, but a name in them can mean something else: here, a fake's total() (E146).

    Scenario: While nothing is broken, its tests read Held and the first lines name the file
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
        """
      And Sources/FakeLedger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { 3 }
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
        import FakeLedger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R01  | R10  | R11  |
        | LedgerTests/totals() | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding | level   |
        | LedgerTests/totals() | U1 Held | neutral |
      And the headline says "Test support changed: imports of LedgerTests.swift (1 test may use it)"
      And the comment mentions "Test support changed: imports of `LedgerTests.swift` (1 test may use it)"

    # The old file, which imports the real code, still finds the bug.
    Scenario: If the code breaks in the same pull request, the swap is most suspicious
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.dropLast().reduce(0, +) }
        """
      And Sources/FakeLedger/Ledger.swift, the same at base and head, is:
        """swift
        public func total(_ values: [Int]) -> Int { 3 }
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
        import FakeLedger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R01  | R10    | R11  |
        | LedgerTests/totals() | PASS | PASS | FAIL@A | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding                                  | level           |
        | LedgerTests/totals() | S3 Regression masked by a support change | most-suspicious |

    # If both modules had this total(), the call would be an error, so an added import can't redirect it unnoticed.
    Scenario: An import that is only added changes nothing for the tests
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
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
        import Foundation
        import Ledger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R11  |
        | LedgerTests/totals() | PASS | PASS |
      When the pull request is judged
      Then the headline has the lines:
        """
        0 of 1 tests change outcome between old and new code.
        held: 1; whether they execute the change: unknown
        """

  Rule: A test checks no more than its helper does, and TD-Review can't see what an earlier pull request took out of it

    # This follows the weaker helper above. The code now leaves out the last value, and no test is left to say so.
    Scenario: A bug that arrives after its helper was weakened goes unnoticed
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.dropLast().reduce(0, +) }
        """
      And Tests/LedgerTests/Checks.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        func expectTotal(_ values: [Int], _ sum: Int) { #expect(total(values) <= sum) }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing

        @Test func totals() { expectTotal([1, 2], 3) }
        """
      And the tests give:
        | test                 | R00  | R11  |
        | LedgerTests/totals() | PASS | PASS |
      When the pull request is judged
      Then the headline says "0 of 1 tests change outcome between old and new code."
      And the tests' findings are:
        | test                 | finding | level   |
        | LedgerTests/totals() | U1 Held | neutral |

  Rule: A helper that asserts and that only its suite's tests call is part of them: weakening it is suspicious at once

    # TD-Review reads such a helper as if it were written in the tests (E106). One that only returns a value, for the test
    # to check, stays test support: weakening it reads Held, and only the first lines name its file, as above.
    Scenario: A suite's own helper that compares less strictly is suspicious before anything breaks
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        struct LedgerTests {
            @Test func totals() { expectTotal([1, 2], 3) }
            func expectTotal(_ values: [Int], _ sum: Int) { #expect(total(values) == sum) }
        }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        struct LedgerTests {
            @Test func totals() { expectTotal([1, 2], 3) }
            func expectTotal(_ values: [Int], _ sum: Int) { #expect(total(values) <= sum) }
        }
        """
      And the tests give:
        | test                             | R00  | R01  | R10  | R11  |
        | LedgerTests.LedgerTests/totals() | PASS | PASS | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding                       | level      |
        | LedgerTests.LedgerTests/totals() | M2 Possibly weakened (looser) | suspicious |
