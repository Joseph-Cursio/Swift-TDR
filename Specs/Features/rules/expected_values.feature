Feature: Where a test keeps the value it expects

  A change made on purpose usually needs a new expected value in a test. That value can be in the test's body, in a list
  kept beside the test, which its `arguments:` only names, or in a snapshot: a file with a saved copy of what the code
  gave before. Where it is decides how revid reads the same change.

  Rule: A new expected value in the test's body reads as an intended change, to be confirmed

    The old test fails on the new code, the new test fails on the old code, and each passes on its own. A reviewer
    still has to say whether the new behaviour is right: a bug written down as the expected value looks the same.

    Scenario: A new expected value in the test's body is to be confirmed
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func label(_ value: Int) -> String { "EUR \(value)" }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func label(_ value: Int) -> String { "\(value) EUR" }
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

        @Test func labels() { #expect(label(3) == "3 EUR") }
        """
      And the tests give:
        | test                 | R00  | R01    | R10    | R11  |
        | LedgerTests/labels() | PASS | FAIL@A | FAIL@A | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                 | finding                      | level  |
        | LedgerTests/labels() | M3 Intended behaviour change | verify |

  Rule: A new snapshot reads the same as a new expected value in the test

    # Today this is "S3 Regression masked by a support change", at the level most-suspicious: an author who updates a
    # snapshot is told that a bug is being hidden, and reviewers learn to skip the worst level. A changed snapshot is to
    # be judged as an edited assertion (§6.4, CL-4), and the report says below that this isn't built. Building CL-4
    # gives M3. If S3 is split instead (option 1 of the issue), this finding gets another title: change the expected row
    # then.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/60
    @wip
    Scenario: A new snapshot is to be confirmed, like a new value in the test
      Given .revid.yml, the same at base and head, is:
        """yaml
        snapshots: ["**/__Snapshots__/**"]
        """
      And Package.swift, the same at base and head, is:
        """swift
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(
            name: "Ledger",
            targets: [
                .target(name: "Ledger"),
                .testTarget(name: "LedgerTests", dependencies: ["Ledger"], resources: [.copy("__Snapshots__")]),
            ]
        )
        """
      And Sources/Ledger/Ledger.swift at base is:
        """swift
        public func label(_ value: Int) -> String { "EUR \(value)" }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func label(_ value: Int) -> String { "\(value) EUR" }
        """
      And Tests/LedgerTests/__Snapshots__/label.txt at base is:
        """
        EUR 3
        """
      And Tests/LedgerTests/__Snapshots__/label.txt at head is:
        """
        3 EUR
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Foundation
        import Testing
        import Ledger

        @Test func labelLooksAsBefore() throws {
            let file = try #require(Bundle.module.url(forResource: "__Snapshots__/label", withExtension: "txt"))
            let saved = try String(contentsOf: file, encoding: .utf8)
            #expect(label(3) == saved.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        """
      And the tests give:
        | test                             | R00  | R01    | R10    | R11  |
        | LedgerTests/labelLooksAsBefore() | PASS | FAIL@A | FAIL@A | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                             | finding                      | level  |
        | LedgerTests/labelLooksAsBefore() | M3 Intended behaviour change | verify |

  Rule: When a test only names its list of cases, a new list that passes where the old one now fails is most suspicious

    revid takes such a list for test support, as it does a helper. A list written out in `@Test(arguments: [...])` is
    part of the test, and an edit to it reads milder (classification/test_cases).

    # The new list passes on the old code too (R01), so it expects nothing new. It only no longer asks for the case that
    # the new code gets wrong.
    Scenario: A named list that loses its failing case reads as a masked regression
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func label(_ value: Int) -> String { "EUR \(value)" }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func label(_ value: Int) -> String { value == 0 ? "" : "EUR \(value)" }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        struct LabelTests {
            static let cases = [(3, "EUR 3"), (0, "EUR 0")]
            @Test(arguments: cases) func labels(value: Int, text: String) { #expect(label(value) == text) }
        }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        struct LabelTests {
            static let cases = [(3, "EUR 3")]
            @Test(arguments: cases) func labels(value: Int, text: String) { #expect(label(value) == text) }
        }
        """
      And the tests give:
        | test                                       | R00  | R01  | R10    | R11  |
        | LedgerTests.LabelTests/labels(value:text:) | PASS | PASS | FAIL@A | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                                       | finding                                  | level           |
        | LedgerTests.LabelTests/labels(value:text:) | S3 Regression masked by a support change | most-suspicious |

    # This is the first scenario's edit with the same results. Only the place of the expected value differs, and so the
    # level is the worst there is. Unlike the list above, the new one fails on the old code (R01): it does expect
    # something new. Should S3 be milder then? And should such a list count as part of the test?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/60
    @undecided
    Scenario: A named list with new expected values reads as a masked regression too
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func label(_ value: Int) -> String { "EUR \(value)" }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func label(_ value: Int) -> String { "\(value) EUR" }
        """
      And Tests/LedgerTests/LedgerTests.swift at base is:
        """swift
        import Testing
        import Ledger

        struct LabelTests {
            static let cases = [(3, "EUR 3"), (0, "EUR 0")]
            @Test(arguments: cases) func labels(value: Int, text: String) { #expect(label(value) == text) }
        }
        """
      And Tests/LedgerTests/LedgerTests.swift at head is:
        """swift
        import Testing
        import Ledger

        struct LabelTests {
            static let cases = [(3, "3 EUR"), (0, "0 EUR")]
            @Test(arguments: cases) func labels(value: Int, text: String) { #expect(label(value) == text) }
        }
        """
      And the tests give:
        | test                                       | R00  | R01    | R10    | R11  |
        | LedgerTests.LabelTests/labels(value:text:) | PASS | FAIL@A | FAIL@A | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                                       | finding                                  | level           |
        | LedgerTests.LabelTests/labels(value:text:) | S3 Regression masked by a support change | most-suspicious |
