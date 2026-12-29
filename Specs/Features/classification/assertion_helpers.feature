Feature: Assertion helpers

  Tests often leave their assertions to a function of their suite. When only that suite's tests call it, it is part
  of what each of them checks, and revid reads it as if it were written in their bodies (E106). Such a test is
  flagged `folded-helper`. Any other helper is test support, and an edit to it marks every test in the target.

  Rule: An edit to a suite's assertion helper is an edit to the tests that call it

    Scenario: The expected value changes
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            @Test func sum() { check(ledger.sum) }
            @Test func name() { #expect(ledger.name == "main") }

            func check(_ value: Int) { #expect(value == 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            @Test func sum() { check(ledger.sum) }
            @Test func name() { #expect(ledger.name == "main") }

            func check(_ value: Int) { #expect(value == 4) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class              | direction | flags         | reason                                                              |
        | LedgerTests.LedgerTests/name()  | unchanged          |           |               |                                                                     |
        | LedgerTests.LedgerTests/sum()   | modified-assertive | changed   | folded-helper | expected 3 → 4; assertion helper `LedgerTests.check` changed (E106) |
        | LedgerTests.LedgerTests/total() | modified-assertive | changed   | folded-helper | expected 3 → 4; assertion helper `LedgerTests.check` changed (E106) |

    # The edit gets the class it would get in the test's own body.
    Scenario Outline: <base> becomes <head>
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            func check(_ value: Int) { <base> }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            func check(_ value: Int) { <head> }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class   | direction   | marker   | flags         |
        | LedgerTests.LedgerTests/total() | <class> | <direction> | <marker> | folded-helper |

      Examples:
        | base                                 | head                                    | class               | direction | marker           |
        | #expect(value == 3)                  | #expect(value <= 3)                     | modified-assertive  | looser    |                  |
        | #expect(value == 3)                  | if value > 0 { #expect(value == 3) }    | modified-assertive  | looser    |                  |
        | #expect(value == 3)                  | _ = value                               | modified-assertive  | looser    |                  |
        | #expect(value == 3)                  | #expect(value == 3); #expect(value > 0) | modified-assertive  | stricter  |                  |
        | #expect(ledger.total(after: 2) == 3) | #expect(ledger.total(after: 5) == 3)    | modified-input      |           |                  |
        | let sum = value; #expect(sum == 3)   | let total = value; #expect(total == 3)  | modified-structural |           |                  |
        | #expect(value == 3)                  | withKnownIssue { #expect(value == 3) }  | silenced            |           | with-known-issue |

    Scenario Outline: The helper can be <what>
      Given the test file, the same at base and head:
        """swift
        <suite> {
            <test> { <call> }
        }
        """
      And the file "Tests/LedgerTests/Checks.swift" at base:
        """swift
        extension LedgerTests {
            <helper> { <assertion> }
        }
        """
      And the file "Tests/LedgerTests/Checks.swift" at head:
        """swift
        extension LedgerTests {
            <helper> { <loosened> }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test          | class              | direction | flags         |
        | <test's name> | modified-assertive | looser    | folded-helper |

      Examples:
        | what             | suite                               | test               | call                     | helper                          | assertion                | loosened                           | test's name                       |
        | in another file  | struct LedgerTests                  | @Test func total() | check(ledger.total)      | func check(_ value: Int)        | #expect(value == 3)      | #expect(value <= 3)                | LedgerTests.LedgerTests/total()   |
        | static           | struct LedgerTests                  | @Test func total() | Self.check(ledger.total) | static func check(_ value: Int) | #expect(value == 3)      | #expect(value <= 3)                | LedgerTests.LedgerTests/total()   |
        | an XCTest method | final class LedgerTests: XCTestCase | func testTotal()   | check(ledger.total)      | func check(_ value: Int)        | XCTAssertEqual(value, 3) | XCTAssertLessThanOrEqual(value, 3) | LedgerTests.LedgerTests/testTotal |

    Scenario: The helper doesn't change
      Given the test file, the same at base and head:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            func check(_ value: Int) { #expect(value == 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class     | flags         |
        | LedgerTests.LedgerTests/total() | unchanged | folded-helper |

  Rule: A helper that anything else uses, or could be mistaken for, is support

    Its edit could reach tests that don't call it, or the call might be of another function.

    Scenario Outline: <who> too
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            @Test func name() { #expect(ledger.name == "main") }

            func check(_ value: Int) { #expect(value == 3) }
            <other member>
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            @Test func name() { #expect(ledger.name == "main") }

            func check(_ value: Int) { #expect(value == 4) }
            <other member>
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class            | flags | cause                                      |
        | LedgerTests.LedgerTests/name()  | support-affected |       | helper Tests/LedgerTests/LedgerTests.swift |
        | LedgerTests.LedgerTests/total() | support-affected |       | helper Tests/LedgerTests/LedgerTests.swift |

      Examples:
        | who                           | other member                                                |
        | Another helper calls it       | func checkBoth() { check(ledger.total); check(ledger.sum) } |
        | The suite's set-up calls it   | init() { check(ledger.opening) }                            |
        | Another function has its name | func check(_ name: String) { #expect(!name.isEmpty) }       |

    Scenario: A test of another suite calls it too
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func total() { Self.check(ledger.total) }
            static func check(_ value: Int) { #expect(value == 3) }
        }
        struct InvoiceTests {
            @Test func total() { LedgerTests.check(invoice.total) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func total() { Self.check(ledger.total) }
            static func check(_ value: Int) { #expect(value == 4) }
        }
        struct InvoiceTests {
            @Test func total() { LedgerTests.check(invoice.total) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                             | class            | flags |
        | LedgerTests.InvoiceTests/total() | support-affected |       |
        | LedgerTests.LedgerTests/total()  | support-affected |       |

    Scenario: A test passes it on instead of calling it
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func totals() { ledger.totals.forEach(check) }
            func check(_ value: Int) { #expect(value == 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func totals() { ledger.totals.forEach(check) }
            func check(_ value: Int) { #expect(value == 4) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                             | class            | flags |
        | LedgerTests.LedgerTests/totals() | support-affected |       |

    # Helpers like this one are common with Swift Testing, and only these tests may call it. Whether it should count
    # is a question for the PRD (after E106).
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario: It is outside the suite
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
        }
        func check(_ value: Int) { #expect(value == 3) }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
        }
        func check(_ value: Int) { #expect(value == 4) }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class            | flags |
        | LedgerTests.LedgerTests/total() | support-affected |       |

    # revid can't tell what a function it doesn't know checks, so it doesn't take one for an assertion by its name.
    # Whether it should is a question for the PRD (after E106).
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario: Its only assertion is a function revid doesn't know
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            func check(_ value: Double) { assertClose(value, 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            func check(_ value: Double) { assertClose(value, 4) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class            | flags |
        | LedgerTests.LedgerTests/total() | support-affected |       |

  Rule: The helper has to be the suite's own in both commits

    Reading it into the tests on one side only would show assertions that came or went, where they only moved.

    Scenario: It moves out of the suite
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            func check(_ value: Int) { #expect(value == 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
        }
        func check(_ value: Int) { #expect(value == 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class            | direction | flags |
        | LedgerTests.LedgerTests/total() | support-affected |           |       |

    Scenario: The set-up starts to call it
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            func check(_ value: Int) { #expect(value == 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            init() { check(ledger.opening) }
            @Test func total() { check(ledger.total) }
            func check(_ value: Int) { #expect(value == 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class            | direction | flags |
        | LedgerTests.LedgerTests/total() | support-affected |           |       |

    # The assertion seems to have gone from the test, and the helper is a changed support file. Which way the test's
    # assertions went is unknown.
    Scenario: It is new
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func total() { #expect(ledger.total == 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func total() { check(ledger.total) }
            func check(_ value: Int) { #expect(value == 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class              | direction | flags | cause                                      |
        | LedgerTests.LedgerTests/total() | modified-assertive | unknown   |       | helper Tests/LedgerTests/LedgerTests.swift |
