Feature: The change class of a test

  TD-Review compares every test at base with the same test at head, without building or running anything, and
  gives it one class (§6.4, CL-1). The class decides which cells and rules judge it. The code here is the
  file Tests/LedgerTests/LedgerTests.swift, and tests are named as the report names them.

  Rule: A test whose code says the same is unchanged

    Scenario: Layout and comments don't count
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test func total() {
            // The opening balance.
            #expect(ledger.total == 3)
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class     |
        | LedgerTests/total() | unchanged |

    Scenario: A renamed test is matched by its body
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test func openingBalance() { #expect(ledger.total == 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                         | class     |
        | LedgerTests/openingBalance() | unchanged |

  Rule: An edit that changes neither the assertions nor the inputs is structural

    Scenario: A local is renamed
      Given the test file at base:
        """swift
        @Test func total() {
            let sum = ledger.total
            #expect(sum == 3)
        }
        """
      And the test file at head:
        """swift
        @Test func total() {
            let total = ledger.total
            #expect(total == 3)
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class               | direction |
        | LedgerTests/total() | modified-structural |           |

    Scenario: The helper a local comes from is renamed
      Given the test file at base:
        """swift
        @Test func total() {
            let entries = openEntries()
            #expect(entries.isEmpty)
        }
        """
      And the test file at head:
        """swift
        @Test func total() {
            let entries = pendingEntries()
            #expect(entries.isEmpty)
        }
        """
      And the file "Tests/LedgerTests/Helpers.swift" at base:
        """swift
        func openEntries() -> [Entry] { ledger.entries.filter(\.isOpen) }
        """
      And the file "Tests/LedgerTests/Helpers.swift" at head:
        """swift
        func pendingEntries() -> [Entry] { ledger.entries.filter(\.isOpen) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class               | direction |
        | LedgerTests/total() | modified-structural |           |

  Rule: An edit to an assertion is assertive, and says which way it went

    Scenario: Two locals swap their values and the assertion stays
      Given the test file at base:
        """swift
        @Test func total() {
            let opening = ledger.opening
            let closing = ledger.closing
            #expect(opening == 3)
        }
        """
      And the test file at head:
        """swift
        @Test func total() {
            let opening = ledger.closing
            let closing = ledger.opening
            #expect(opening == 3)
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class              | direction |
        | LedgerTests/total() | modified-assertive | changed   |

    Scenario Outline: The compared value comes from <another source> now
      Given the test file at base:
        """swift
        @Test func total() {
            let opening = ledger.opening
            let closing = ledger.closing
            #expect(opening.count <= closing.count)
            #expect(<before> == 3)
        }
        """
      And the test file at head:
        """swift
        @Test func total() {
            let opening = ledger.opening
            let closing = ledger.closing
            #expect(opening.count <= closing.count)
            #expect(<after> == 3)
        }
        """
      And the file "Tests/LedgerTests/Helpers.swift" at base:
        """swift
        func total(_ entries: [Entry]) -> Int { entries.reduce(0) { $0 + $1.amount } }
        func checkedTotal(_ entries: [Entry]) -> Int { max(0, total(entries)) }
        """
      And the file "Tests/LedgerTests/Helpers.swift" at head:
        """swift
        func total(_ entries: [Entry]) -> Int { entries.reduce(0) { $0 + $1.amount } }
        func checkedTotal(_ entries: [Entry]) -> Int { max(0, total(entries)) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class              | direction |
        | LedgerTests/total() | modified-assertive | changed   |

      Examples:
        | another source   | before         | after                 |
        | another function | total(entries) | checkedTotal(entries) |
        | another local    | total(opening) | total(closing)        |

    Scenario: The local two others are combined in has them the other way round
      Given the test file at base:
        """swift
        @Test func total() {
            let opening = ledger.opening
            let closing = ledger.closing
            let change = difference(opening, closing)
            #expect(change == 3)
        }
        """
      And the test file at head:
        """swift
        @Test func total() {
            let opening = ledger.closing
            let closing = ledger.opening
            let change = difference(opening, closing)
            #expect(change == 3)
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class              | direction |
        | LedgerTests/total() | modified-assertive | changed   |

    Scenario: A local comes from another helper, and both helpers were there before
      Given the test file at base:
        """swift
        @Test func total() {
            let entries = openEntries()
            #expect(entries.isEmpty)
        }
        """
      And the test file at head:
        """swift
        @Test func total() {
            let entries = allEntries()
            #expect(entries.isEmpty)
        }
        """
      And the file "Tests/LedgerTests/Helpers.swift" at base:
        """swift
        func openEntries() -> [Entry] { ledger.entries.filter(\.isOpen) }
        func allEntries() -> [Entry] { ledger.entries }
        """
      And the file "Tests/LedgerTests/Helpers.swift" at head:
        """swift
        func openEntries() -> [Entry] { ledger.entries.filter(\.isOpen) }
        func allEntries() -> [Entry] { ledger.entries }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class              | direction |
        | LedgerTests/total() | modified-assertive | changed   |

    Scenario Outline: <base> becomes <head>
      Given the test file at base:
        """swift
        @Test func total() throws { <base> }
        """
      And the test file at head:
        """swift
        @Test func total() throws { <head> }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class              | direction   |
        | LedgerTests/total() | modified-assertive | <direction> |

      Examples: The same assertion, written differently
        | base                                        | head                                        | direction |
        | #expect(ledger.total == 3)                  | #expect(ledger.total <= 3)                  | looser    |
        | #expect(ledger.total <= 3)                  | #expect(ledger.total == 3)                  | stricter  |
        | #expect(ledger.total == 3)                  | #expect(ledger.total == 4)                  | changed   |
        | try #require(ledger.total == 3)             | #expect(ledger.total == 3)                  | looser    |
        | XCTAssertEqual(ledger.rate, 2, accuracy: 1) | XCTAssertEqual(ledger.rate, 2, accuracy: 5) | looser    |

      Examples: More or fewer assertions
        | base                                                   | head                                                   | direction |
        | #expect(ledger.total == 3); #expect(ledger.count == 1) | #expect(ledger.total == 3)                             | looser    |
        | #expect(ledger.total == 3)                             | #expect(ledger.total == 3); #expect(ledger.count == 1) | stricter  |

      # The last one tries 5 instead of 2, and the added check says nothing about that (E148).
      Examples: An added assertion, and the inputs of the one before it
        | base                                | head                                                                     | direction |
        | #expect(ledger.total(after: 2) < 9) | #expect(ledger.total(after: 2) < 9); #expect(ledger.isOpen)              | stricter  |
        | #expect(ledger.total(after: 2) < 9) | #expect(ledger.total(after: 2) < 9); #expect(ledger.total(after: 5) < 9) | stricter  |
        | #expect(ledger.total(after: 2) < 9) | #expect(ledger.total(after: 5) < 9); #expect(ledger.isOpen)              | changed   |

      Examples: The code around the assertion
        | base                                           | head                                                            | direction |
        | #expect(ledger.total == 3)                     | if ledger.isOpen { #expect(ledger.total == 3) }                 | looser    |
        | try ledger.close(); #expect(ledger.total == 3) | try? ledger.close(); #expect(ledger.total == 3)                 | looser    |
        | #expect(ledger.total == 3)                     | guard ledger.isOpen else { return }; #expect(ledger.total == 3) | looser    |

    Scenario: The report says why
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test func total() { #expect(ledger.total <= 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class              | reason  |
        | LedgerTests/total() | modified-assertive | == → <= |

  Rule: An edit to what the test feeds the code is an input change

    Scenario: A literal argument changes
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total(after: 2) == 3) }
        """
      And the test file at head:
        """swift
        @Test func total() { #expect(ledger.total(after: 5) == 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class          | direction |
        | LedgerTests/total() | modified-input |           |

    Scenario: A name takes over another local's literal
      Given the test file at base:
        """swift
        @Test func total() {
            let first = 1
            let second = 2
            ledger.close(second)
            #expect(ledger.isClosed)
        }
        """
      And the test file at head:
        """swift
        @Test func total() {
            let second = 1
            let third = 2
            ledger.close(second)
            #expect(ledger.isClosed)
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class          | direction |
        | LedgerTests/total() | modified-input |           |

    Scenario: A parameterised test's arguments change
      Given the test file at base:
        """swift
        @Test(arguments: [1, 2]) func rounds(value: Int) { #expect(ledger.rounds(value)) }
        """
      And the test file at head:
        """swift
        @Test(arguments: [1, 2, 3]) func rounds(value: Int) { #expect(ledger.rounds(value)) }
        """
      When the tests are classified
      Then the change classes are:
        | test                       | class          | direction |
        | LedgerTests/rounds(value:) | modified-input | stricter  |

  Rule: A test at only one revision is new or dropped

    Scenario: One test is replaced by another
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test func count() { #expect(ledger.count == 1) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class   |
        | LedgerTests/count() | new     |
        | LedgerTests/total() | dropped |

  Rule: A test that still exists but no longer checks is silenced

    Scenario Outline: The report marks it <marker>
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        <head>
        """
      When the tests are classified
      Then the change classes are:
        | test                | class    | marker   |
        | LedgerTests/total() | silenced | <marker> |

      Examples:
        | marker           | head                                                                  |
        | disabled         | @Test(.disabled("slow")) func total() { #expect(ledger.total == 3) }  |
        | enabled-if       | @Test(.enabled(if: isCI)) func total() { #expect(ledger.total == 3) } |
        | with-known-issue | @Test func total() { withKnownIssue { #expect(ledger.total == 3) } }  |

    Scenario: An XCTest method loses its test prefix
      Given the test file at base:
        """swift
        final class LedgerTests: XCTestCase {
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      And the test file at head:
        """swift
        final class LedgerTests: XCTestCase {
            func skipped_testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                              | class    | marker                 |
        | LedgerTests.LedgerTests/testTotal | silenced | no-longer-discoverable |

    Scenario: A silenced test is silenced whatever else changed in it
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test(.disabled()) func total() { #expect(ledger.total == 4) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class    |
        | LedgerTests/total() | silenced |

  Rule: A test whose own code is the same but whose support changed is support-affected

    Scenario: A helper is weakened in a suite that is renamed
      Given the test file at base:
        """swift
        @Suite struct LedgerTests {
            func balanced(_ total: Int) -> Bool { total == 3 }
            @Test func total() { #expect(balanced(ledger.total)) }
        }
        """
      And the test file at head:
        """swift
        @Suite struct BalanceTests {
            func balanced(_ total: Int) -> Bool { true }
            @Test func total() { #expect(balanced(ledger.total)) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                             | class            |
        | LedgerTests.BalanceTests/total() | support-affected |

    Scenario: A suite is renamed and nothing else changes
      Given the test file at base:
        """swift
        @Suite("Ledger") struct LedgerTests {
            func balanced(_ total: Int) -> Bool { total == 3 }
            @Test func total() { #expect(balanced(ledger.total)) }
        }
        """
      And the test file at head:
        """swift
        @Suite("Balance") struct BalanceTests {
            func balanced(_ total: Int) -> Bool { total == 3 }
            @Test func total() { #expect(balanced(ledger.total)) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                             | class     |
        | LedgerTests.BalanceTests/total() | unchanged |

    Scenario: A helper changes, and every test in the target may use it
      Given the test file, the same at base and head:
        """swift
        @Test func total() { #expect(makeLedger().total == 3) }
        @Test func name() { #expect(Ledger.name == "main") }
        """
      And the file "Tests/LedgerTests/Helpers.swift" at base:
        """swift
        func makeLedger() -> Ledger { Ledger(opening: 3) }
        """
      And the file "Tests/LedgerTests/Helpers.swift" at head:
        """swift
        func makeLedger() -> Ledger { Ledger(opening: 3, currency: .euro) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class            | cause                                  |
        | LedgerTests/name()  | support-affected | helper Tests/LedgerTests/Helpers.swift |
        | LedgerTests/total() | support-affected | helper Tests/LedgerTests/Helpers.swift |

    Scenario: A file the tests may read changes
      Given the test file, the same at base and head:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the file "Tests/LedgerTests/Fixtures/ledger.json" at base:
        """json
        {"opening": 3}
        """
      And the file "Tests/LedgerTests/Fixtures/ledger.json" at head:
        """json
        {"opening": 4}
        """
      When the tests are classified
      Then the change classes are:
        | test                | class            | cause                                           |
        | LedgerTests/total() | support-affected | resource Tests/LedgerTests/Fixtures/ledger.json |

    Scenario: A test that was edited too keeps its own class, and the cause is still listed
      Given the test file at base:
        """swift
        @Test func total() { #expect(makeLedger().total == 3) }
        func makeLedger() -> Ledger { Ledger(opening: 3) }
        """
      And the test file at head:
        """swift
        @Test func total() { #expect(makeLedger().total == 4) }
        func makeLedger() -> Ledger { Ledger(opening: 4) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class              | direction | cause                                      |
        | LedgerTests/total() | modified-assertive | changed   | helper Tests/LedgerTests/LedgerTests.swift |
