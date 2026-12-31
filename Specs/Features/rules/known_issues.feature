Feature: Tests that expect a failure

  In Swift Testing, `withKnownIssue { … }` says that the code inside is expected to fail. The test then counts as passed
  as long as it does fail, and revid writes XFAIL. Teams use it for two things: to write down a bug that isn't fixed
  yet, and to check that a test helper of their own reports a failure when it should.

  Rule: A new test whose only failure on the new code is a known issue reads "Born silenced"

    # The test writes down a bug that both codes have. It would not notice if total() became wrong in another way.
    Scenario: A new test that writes down an open bug reads Born silenced
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.filter { $0 > 0 }.reduce(0, +) }
        public func label(_ value: Int) -> String { "EUR \(value)" }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.filter { $0 > 0 }.reduce(0, +) }
        public func label(_ value: Int) -> String { "EUR " + String(value) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func labels() { #expect(label(3) == "EUR 3") }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func labels() { #expect(label(3) == "EUR 3") }
        @Test func refunds() {
            withKnownIssue("Refunds are left out") { #expect(total([5, -2]) == 3) }
        }
        """
      And the tests give:
        | test                  | R00  | R01   | R11   |
        | LedgerTests/labels()  | PASS |       | PASS  |
        | LedgerTests/refunds() |      | XFAIL | XFAIL |
      When the pull request is judged
      Then the tests' findings are:
        | test                  | finding          | level      |
        | LedgerTests/labels()  | U1 Held          | neutral    |
        | LedgerTests/refunds() | N5 Born silenced | suspicious |

    # The package is a library of test helpers, and the test checks that expectBalanced() reports a failure with a clear
    # message. It fails on the old code and does its job on the new one, which is what "Demonstrates change" (N1) stands
    # for. The report says "Born silenced", suspicious, and that 0 tests change outcome. Should a test count as evidence
    # when it fails on the old code and reaches its known issue on the new?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/72
    @undecided
    Scenario: A new test that a helper reports a failure reads Born silenced, though it fails without the change
      Given Sources/Ledger/Expectations.swift at base is:
        """swift
        import Testing

        public func expectBalanced(
            debit: Int, credit: Int, sourceLocation: SourceLocation = #_sourceLocation
        ) {
            #expect(debit == credit, "not balanced", sourceLocation: sourceLocation)
        }
        """
      And Sources/Ledger/Expectations.swift at head is:
        """swift
        import Testing

        public func expectBalanced(
            debit: Int, credit: Int, sourceLocation: SourceLocation = #_sourceLocation
        ) {
            #expect(debit == credit, "off by \(debit - credit)", sourceLocation: sourceLocation)
        }
        """
      And Tests/LedgerTests/ExpectationsTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func equalSumsPass() { expectBalanced(debit: 3, credit: 3) }
        """
      And Tests/LedgerTests/ExpectationsTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func equalSumsPass() { expectBalanced(debit: 3, credit: 3) }
        @Test func theMessageHasTheDifference() {
            withKnownIssue { expectBalanced(debit: 5, credit: 3) } matching: { issue in
                issue.comments.contains("off by 2")
            }
        }
        """
      And the tests give:
        | test                                     | R00  | R01    | R11   |
        | LedgerTests/equalSumsPass()              | PASS |        | PASS  |
        | LedgerTests/theMessageHasTheDifference() |      | FAIL@A | XFAIL |
      When the pull request is judged
      Then the headline says "0 of 2 tests change outcome between old and new code."
      And the tests' findings are:
        | test                                     | finding          | level      |
        | LedgerTests/equalSumsPass()              | U1 Held          | neutral    |
        | LedgerTests/theMessageHasTheDifference() | N5 Born silenced | suspicious |

  Rule: An unedited test whose known issue happens on both codes is Indeterminate

    # The known issue is still there, as expected, so nothing about this test is in doubt. Yet every pull request of a
    # package with such tests lists them as Indeterminate, and reviewers learn to skip that level. A test skipped on
    # both codes is neutral (U9). Should this be neutral too?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/72
    @undecided
    Scenario: A known issue that the pull request doesn't touch is Indeterminate
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.filter { $0 > 0 }.reduce(0, +) }
        public func label(_ value: Int) -> String { "EUR \(value)" }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.filter { $0 > 0 }.reduce(0, +) }
        public func label(_ value: Int) -> String { "EUR " + String(value) }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func labels() { #expect(label(3) == "EUR 3") }
        @Test func refunds() {
            withKnownIssue("Refunds are left out") { #expect(total([5, -2]) == 3) }
        }
        """
      And the tests give:
        | test                  | R00   | R11   |
        | LedgerTests/labels()  | PASS  | PASS  |
        | LedgerTests/refunds() | XFAIL | XFAIL |
      When the pull request is judged
      Then the tests' findings are:
        | test                  | finding                              | level         |
        | LedgerTests/labels()  | U1 Held                              | neutral       |
        | LedgerTests/refunds() | Indeterminate: R00 XFAIL · R11 XFAIL | indeterminate |

  Rule: A known issue that ends with the change is a note, if the test is unedited or no longer expects the failure

    Taking the known issue out also makes it a changed outcome. The test is usually Indeterminate if it was edited and
    keeps its `withKnownIssue`, or if its new version doesn't compile with the old code.

    This is about a known issue that is always expected. When one marked `isIntermittent: true` doesn't happen, the test
    simply passes, and revid can't tell what that means: R00 XFAIL and R11 PASS are Indeterminate.

    # The issue still happens in the old test on the old code (R00), and no longer on the new code (R10). The new test
    # has no `withKnownIssue`, so it fails on the old code and passes on the new.
    Scenario: A fixed bug whose known issue is taken away is a note, and a changed outcome
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.filter { $0 > 0 }.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func refunds() {
            withKnownIssue("Refunds are left out") { #expect(total([5, -2]) == 3) }
        }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func refunds() {
            #expect(total([5, -2]) == 3)
        }
        """
      And the tests give:
        | test                  | R00   | R01    | R10   | R11  |
        | LedgerTests/refunds() | XFAIL | FAIL@A | XPASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                  | finding                             | level |
        | LedgerTests/refunds() | U7 Known issue no longer reproduces | note  |
      And the headline says "1 of 1 tests change outcome between old and new code (1 note)."

    # `swift test` fails at head here, as Swift Testing reports "Known issue was not recorded". No outcome counts as
    # changed, and the finding is only a note, but the first lines say that the test fails.
    Scenario: A fixed bug whose known issue is left in is a note, and the first lines say that the test fails
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.filter { $0 > 0 }.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func refunds() {
            withKnownIssue("Refunds are left out") { #expect(total([5, -2]) == 3) }
        }
        """
      And the tests give:
        | test                  | R00   | R11   |
        | LedgerTests/refunds() | XFAIL | XPASS |
      When the pull request is judged
      Then the headline says "0 of 1 tests change outcome between old and new code."
      And the headline says "1 test fails on the new code: LedgerTests/refunds()"
      And the tests' findings are:
        | test                  | finding                             | level |
        | LedgerTests/refunds() | U7 Known issue no longer reproduces | note  |
