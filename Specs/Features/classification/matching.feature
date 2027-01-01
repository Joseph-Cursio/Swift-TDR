Feature: Which test at head is which test at base

  Before a test can be compared, TD-Review has to find it in the other commit. It goes by name first, and then by body
  (§6.3, ID-5). A test it can't find there is new or dropped (or silenced, see classification/silencing), and a dropped
  test is judged much more strictly than an edited one. When several tests could be the one, TD-Review matches none of
  them and links them. A test both renamed and edited isn't matched. The report joins the two only when the
  old one would fail on the new code and the new one demonstrates the same change (X1r, rules/dropped_and_silenced).

  Rule: A test keeps its identity by name, whichever file of its target it is in

    Scenario: A test moves to another file and is edited
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the file "Tests/LedgerTests/BalanceTests.swift" at head:
        """swift
        @Test func total() { #expect(ledger.total == 4) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | test at base        | class              | direction |
        | LedgerTests/total() | LedgerTests/total() | modified-assertive | changed   |

  Rule: A test whose name changed is matched by its body, if nothing in it changed

    # The suite and the target are part of a test's name, so a move changes it. InvoiceTests is a target the package
    # already had: adding one changes Package.swift, and the test is then support-affected (D11).
    Scenario Outline: A test moves <where>
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the file "<file>" at head:
        """swift
        <head>
        """
      When the tests are classified
      Then the change classes are:
        | test   | test at base        | class     |
        | <test> | LedgerTests/total() | unchanged |

      Examples:
        | where                  | file                                  | head                                                                             | test                             |
        | into a suite           | Tests/LedgerTests/LedgerTests.swift   | @Suite struct BalanceTests { @Test func total() { #expect(ledger.total == 3) } } | LedgerTests.BalanceTests/total() |
        | to another test target | Tests/InvoiceTests/InvoiceTests.swift | @Test func total() { #expect(ledger.total == 3) }                                | InvoiceTests/total()             |

    # A parameterised test's arguments aren't in its body, so they can change with the name.
    Scenario: A parameterised test is renamed and loses an argument
      Given the test file at base:
        """swift
        @Test(arguments: [1, 2, 3]) func rounds(value: Int) { #expect(ledger.rounds(value)) }
        """
      And the test file at head:
        """swift
        @Test(arguments: [1, 2]) func roundsUp(value: Int) { #expect(ledger.rounds(value)) }
        """
      When the tests are classified
      Then the change classes are:
        | test                         | test at base               | class          |
        | LedgerTests/roundsUp(value:) | LedgerTests/rounds(value:) | modified-input |

    Scenario: Two empty tests aren't the same test
      Given the test file at base:
        """swift
        @Test func total() {}
        """
      And the test file at head:
        """swift
        @Test func count() {}
        """
      When the tests are classified
      Then the change classes are:
        | test                | class   |
        | LedgerTests/count() | new     |
        | LedgerTests/total() | dropped |

    # The body has to be the same under the same framework (D2).
    Scenario: An XCTest method becomes a Swift Testing test
      Given the test file at base:
        """swift
        final class LedgerTests: XCTestCase {
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func total() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                              | class   |
        | LedgerTests.LedgerTests/testTotal | dropped |
        | LedgerTests.LedgerTests/total()   | new     |

    Scenario: A test moves to a suite whose helper of the same name is weaker
      Given the test file at base:
        """swift
        @Suite struct LedgerTests {
            func accepts(_ total: Int) -> Bool { total == 3 }
            @Test func sum() { #expect(accepts(ledger.total)) }
            @Test func three() { #expect(accepts(3)) }
        }
        @Suite struct DraftTests {
            func accepts(_ total: Int) -> Bool { true }
            @Test func any() { #expect(accepts(0)) }
        }
        """
      And the test file at head:
        """swift
        @Suite struct LedgerTests {
            func accepts(_ total: Int) -> Bool { total == 3 }
            @Test func three() { #expect(accepts(3)) }
        }
        @Suite struct DraftTests {
            func accepts(_ total: Int) -> Bool { true }
            @Test func sum() { #expect(accepts(ledger.total)) }
            @Test func any() { #expect(accepts(0)) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | test at base                    | class            |
        | LedgerTests.DraftTests/any()    | LedgerTests.DraftTests/any()    | unchanged        |
        | LedgerTests.DraftTests/sum()    | LedgerTests.LedgerTests/sum()   | support-affected |
        | LedgerTests.LedgerTests/three() | LedgerTests.LedgerTests/three() | unchanged        |

    # Which type a value has isn't known. Both targets give Int an isThree, so the test probably uses them (D9).
    Scenario: A test moves to a target whose extension of the same type is weaker
      Given the test file at base:
        """swift
        extension Int { var isThree: Bool { self == 3 } }
        @Test func sum() { #expect(ledger.total.isThree) }
        @Test func three() { #expect(3.isThree) }
        """
      And the file "Tests/DraftTests/DraftTests.swift" at base:
        """swift
        extension Int { var isThree: Bool { true } }
        @Test func any() { #expect(0.isThree) }
        """
      And the test file at head:
        """swift
        extension Int { var isThree: Bool { self == 3 } }
        @Test func three() { #expect(3.isThree) }
        """
      And the file "Tests/DraftTests/DraftTests.swift" at head:
        """swift
        extension Int { var isThree: Bool { true } }
        @Test func sum() { #expect(ledger.total.isThree) }
        @Test func any() { #expect(0.isThree) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | test at base        | class            | cause                                    |
        | DraftTests/any()    | DraftTests/any()    | unchanged        |                                          |
        | DraftTests/sum()    | LedgerTests/sum()   | support-affected | helper Tests/DraftTests/DraftTests.swift |
        | LedgerTests/three() | LedgerTests/three() | unchanged        |                                          |

  Rule: A test whose name changed, and whose body was edited too, is a dropped test and a new one

    # Only an identical body matches until TD-Review can measure how alike two bodies are (SW-18). To have an edit judged
    # as an edit, keep the name.
    Scenario Outline: A test is <change> and edited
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
        | test                | test at base        | class   |
        | <new test>          |                     | new     |
        | LedgerTests/total() | LedgerTests/total() | dropped |

      Examples:
        | change             | head                                                                             | new test                         |
        | renamed            | @Test func openingBalance() { #expect(ledger.total == 4) }                       | LedgerTests/openingBalance()     |
        | moved into a suite | @Suite struct BalanceTests { @Test func total() { #expect(ledger.total == 4) } } | LedgerTests.BalanceTests/total() |

  Rule: When several tests have the same body, TD-Review matches none of them and says which it might be

    # Picking one could hide that a test was removed (D2). The report calls the link a possible split.
    Scenario: A test is copied under two new names
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test func opening() { #expect(ledger.total == 3) }
        @Test func closing() { #expect(ledger.total == 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                  | class   | possible split                               |
        | LedgerTests/closing() | new     | LedgerTests/total()                          |
        | LedgerTests/opening() | new     | LedgerTests/total()                          |
        | LedgerTests/total()   | dropped | LedgerTests/closing(), LedgerTests/opening() |

    Scenario: Two tests with the same body become one
      Given the test file at base:
        """swift
        @Test func opening() { #expect(ledger.total == 3) }
        @Test func closing() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                  | class   | possible split                               |
        | LedgerTests/closing() | dropped | LedgerTests/total()                          |
        | LedgerTests/opening() | dropped | LedgerTests/total()                          |
        | LedgerTests/total()   | new     | LedgerTests/closing(), LedgerTests/opening() |

    # The name comes first, so a copy beside the original takes nothing from it.
    Scenario: A test is copied and the original stays
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        @Test func closing() { #expect(ledger.total == 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                  | class     | possible split |
        | LedgerTests/closing() | new       |                |
        | LedgerTests/total()   | unchanged |                |

  Rule: Two tests of one name in a target are told apart by their files

    # The report prints the file with both names (ID-3), including the one of the test that was there before. That is
    # also the name a known-flaky list has to have.
    Scenario: The pull request adds a second total()
      Given the test file, the same at base and head:
        """swift
        @Test private func total() { #expect(ledger.total == 3) }
        """
      And the file "Tests/LedgerTests/DraftTests.swift" at head:
        """swift
        @Test private func total() { #expect(draft.total == 0) }
        """
      When the tests are classified
      Then the change classes are:
        | test                                                      | class     | flags              |
        | LedgerTests/total() (Tests/LedgerTests/DraftTests.swift)  | new       | location-dependent |
        | LedgerTests/total() (Tests/LedgerTests/LedgerTests.swift) | unchanged | location-dependent |
