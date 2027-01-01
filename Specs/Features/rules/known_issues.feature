Feature: Tests that expect a failure

  In Swift Testing, `withKnownIssue { … }` says that the code inside is expected to fail. The test then counts as passed
  as long as it does fail, and TD-Review writes XFAIL. Teams use it for two things: to write down a bug that isn't fixed
  yet, and to check that a test helper of their own reports a failure when it should.

  So TD-Review compares a known issue that happens as a pass (E127). There are two cases in which it doesn't. If the same
  test also passes without its known issue on one side, TD-Review can't tell what that means. And a known issue that the
  old code's run didn't show may be the pull request's own bug, so TD-Review doesn't let it pass for a plain success.

  Rule: A new test with a known issue is judged by what it did on the old code

    # The test writes down a bug that both codes have, so it shows nothing about the change.
    Scenario: A new test that writes down an open bug doesn't discriminate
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
        | test                  | finding                  | level   |
        | LedgerTests/labels()  | U1 Held                  | neutral |
        | LedgerTests/refunds() | N3 Does not discriminate | note    |

    # The package is a library of test helpers, and the test checks that expectBalanced() reports a failure with a clear
    # message. It fails on the old code and does its job on the new one. The level is verify and not expected, because
    # somebody should confirm that the known issue is meant.
    Scenario: A new test that a helper reports a failure is evidence for the change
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
      Then the headline says "1 of 2 tests change outcome between old and new code (1 verify)."
      And the headline says "Test quality: new/modified tests: 1 of 1 discriminate (N6)"
      And the tests' findings are:
        | test                                     | finding                                    | level   |
        | LedgerTests/equalSumsPass()              | U1 Held                                    | neutral |
        | LedgerTests/theMessageHasTheDifference() | N6 Demonstrates change, with a known issue | verify  |

    # The pull request breaks total(), and its new test files the bug away as a known issue. An honest test of a repaired
    # helper gives the same two results, so this can't count as evidence.
    Scenario: A new test whose known issue came with the change is suspicious
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.filter { $0 > 0 }.reduce(0, +) }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        @Test func adds() { #expect(total([5, 2]) == 7) }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func adds() { #expect(total([5, 2]) == 7) }
        @Test func refunds() {
            withKnownIssue("Refunds are left out") { #expect(total([5, -2]) == 3) }
        }
        """
      And the tests give:
        | test                  | R00  | R01   | R11   |
        | LedgerTests/adds()    | PASS |       | PASS  |
        | LedgerTests/refunds() |      | XPASS | XFAIL |
      When the pull request is judged
      Then the headline says "0 of 2 tests change outcome between old and new code."
      And the tests' findings are:
        | test                  | finding                             | level      |
        | LedgerTests/adds()    | U1 Held                             | neutral    |
        | LedgerTests/refunds() | N7 Known issue on the new code only | suspicious |

  Rule: An unedited test with a known issue is judged like any other, but never counts as held

    # Like a test skipped on both codes, it is neutral, and folded away in the report.
    Scenario: A known issue that the pull request doesn't touch is neutral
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
        | test                  | finding                       | level   |
        | LedgerTests/labels()  | U1 Held                       | neutral |
        | LedgerTests/refunds() | U10 Known issue on both sides | neutral |
      And the headline says "1 other neutral · held: 1; whether they execute the change: unknown"

    # The known issue is still there, and label(), which has none, is broken.
    Scenario: A check outside the known issue breaks
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.filter { $0 > 0 }.reduce(0, +) }
        public func label(_ value: Int) -> String { "EUR \(value)" }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.filter { $0 > 0 }.reduce(0, +) }
        public func label(_ value: Int) -> String { "EUR" }
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func refunds() {
            withKnownIssue("Refunds are left out") { #expect(total([5, -2]) == 3) }
            #expect(label(3) == "EUR 3")
        }
        """
      And the tests give:
        | test                  | R00   | R11    |
        | LedgerTests/refunds() | XFAIL | FAIL@A |
      When the pull request is judged
      Then the headline says "1 of 1 tests change outcome between old and new code (1 suspicious)."
      And the tests' findings are:
        | test                  | finding       | level      |
        | LedgerTests/refunds() | U2 Regression | suspicious |

  Rule: Edited, removed and support-affected tests read a known issue as a pass too

    # Three of the rules' patterns, with XFAIL where they have PASS.
    Scenario Outline: A <class> test reads <rule>
      Given a <class> test
      And its cells are R00 <R00>, R01 <R01>, R10 <R10> and R11 <R11>
      When the row is judged
      Then the primary finding is <rule> at level <level>

      Examples:
        | class            | R00   | R01    | R10    | R11   | rule | level           |
        | modified-input   | XFAIL | FAIL@A | FAIL@A | XFAIL | M3   | verify          |
        | modified-input   | XFAIL | XFAIL  | FAIL@A | XFAIL | M4   | suspicious      |
        | support-affected | XFAIL | XFAIL  | FAIL@A | XFAIL | S3   | most-suspicious |

    # Taking out a test because its ordinary check would fail now is what X1 is for, with or without a known issue.
    Scenario: A removed test with a known issue would fail now
      Given a dropped test
      And its cells are R00 XFAIL and R10 FAIL@A
      When the row is judged
      Then the primary finding is X1 at level most-suspicious

    # The test passes without its known issue on one side, so it isn't clear what the known issue says.
    Scenario Outline: Results <R00> and <R11> are Indeterminate
      Given an unchanged test
      And its cells are R00 <R00> and R11 <R11>
      When the row is judged
      Then the primary finding is gate at level indeterminate
      And it reads "Indeterminate: <reason>"

      Examples:
        | R00   | R11   | reason    |
        | PASS  | XFAIL | R11 XFAIL |
        | XFAIL | PASS  | R00 XFAIL |
        | XPASS | XFAIL | R11 XFAIL |

  Rule: A known issue that ends with the change is a note, if the test is unedited or no longer expects the failure

    Taking the known issue out also makes it a changed outcome. The test is usually Indeterminate if it was edited and
    keeps its `withKnownIssue`, or if its new version doesn't compile with the old code.

    This is about a known issue that is always expected. When one marked `isIntermittent: true` doesn't happen, the test
    simply passes, and TD-Review can't tell what that means: R00 XFAIL and R11 PASS are Indeterminate.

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
    # changed, and the finding is only a note, as the fix is usually welcome. But the first lines say that the test fails,
    # and the finding says what to do.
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
