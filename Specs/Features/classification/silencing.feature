Feature: When a test counts as silenced

  A test can stop checking without being removed: it is skipped, expected to fail, or no longer found. TD-Review calls
  that silenced (SW-15) and judges it as strictly as a removal (rules/dropped_and_silenced). It reads the code only,
  so it can't say whether a condition holds: a test skipped only on Linux is silenced everywhere. The marker is the
  report's name for what silenced the test.

  Rule: A skip or expected failure added to the test, its suite's attribute or the set-up before each test silences it

    One added in a helper counts only if TD-Review reads the helper as part of the test (classification/assertion_helpers).
    Otherwise the test is support-affected (D4, D9).

    Scenario Outline: An XCTest method calls <call>
      Given the test file at base:
        """swift
        final class LedgerTests: XCTestCase {
            func testTotal() throws { XCTAssertEqual(ledger.total, 3) }
        }
        """
      And the test file at head:
        """swift
        final class LedgerTests: XCTestCase {
            func testTotal() throws { <call>; XCTAssertEqual(ledger.total, 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                              | class    | marker   |
        | LedgerTests.LedgerTests/testTotal | silenced | <marker> |

      Examples:
        | call                      | marker           |
        | throw XCTSkip("slow")     | xctskip          |
        | try XCTSkipIf(isLinux)    | xctskip          |
        | XCTExpectFailure("wrong") | xctexpectfailure |

    Scenario: The skip is in the class's set-up
      Given the test file at base:
        """swift
        final class LedgerTests: XCTestCase {
            override func setUpWithError() throws { ledger.open() }
            func testName() { XCTAssertEqual(ledger.name, "main") }
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      And the test file at head:
        """swift
        final class LedgerTests: XCTestCase {
            override func setUpWithError() throws { try XCTSkipIf(isLinux); ledger.open() }
            func testName() { XCTAssertEqual(ledger.name, "main") }
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                              | class    | marker  |
        | LedgerTests.LedgerTests/testName  | silenced | xctskip |
        | LedgerTests.LedgerTests/testTotal | silenced | xctskip |

    # The suite's attribute is code the target's tests share, so a test outside the suite is support-affected (D9).
    Scenario: A whole suite is disabled
      Given the test file at base:
        """swift
        @Suite struct BalanceTests {
            @Test func total() { #expect(ledger.total == 3) }
        }
        @Test func name() { #expect(ledger.name == "main") }
        """
      And the test file at head:
        """swift
        @Suite(.disabled("slow")) struct BalanceTests {
            @Test func total() { #expect(ledger.total == 3) }
        }
        @Test func name() { #expect(ledger.name == "main") }
        """
      When the tests are classified
      Then the change classes are:
        | test                             | class            | marker   |
        | LedgerTests.BalanceTests/total() | silenced         | disabled |
        | LedgerTests/name()               | support-affected |          |

  Rule: An assertion put in a loop with a break, return or continue is silenced, not just loosened

    Such a loop may be a retry, which gives a failing check another chance. TD-Review goes by the shape of the loop alone
    (D5). It doesn't work out whether a failed attempt would still fail the test, as a failed #expect does. A for or
    while loop with none of the three may run no check at all, so the assertion is looser (D12).

    Scenario Outline: The assertion is put in <a loop>
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test func total() { <head> }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class   | direction   | marker   |
        | LedgerTests/total() | <class> | <direction> | <marker> |

      Examples:
        | a loop                 | head                                                                      | class              | direction | marker     |
        | a loop with a break    | for _ in 1...3 { #expect(ledger.total == 3); if ledger.isOpen { break } } | silenced           |           | retry-loop |
        | a loop with a return   | while true { #expect(ledger.total == 3); if ledger.isOpen { return } }    | silenced           |           | retry-loop |
        | a loop with neither    | for _ in 1...3 { #expect(ledger.total == 3) }                             | modified-assertive | looser    |            |

    # This loop retries nothing: it checks every ledger but the closed ones. D5 says going by the shape may need tuning.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario: A loop over several cases skips one
      Given the test file at base:
        """swift
        @Test func totals() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test func totals() {
            for ledger in ledgers {
                if ledger.isClosed { continue }
                #expect(ledger.total == 3)
            }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                 | class    | marker     |
        | LedgerTests/totals() | silenced | retry-loop |

  Rule: Putting a test under #if silences it

    TD-Review doesn't know which conditions hold where the tests run, so every #if added around a test counts, whatever its
    condition (D4). Changing the condition of one that was there doesn't, unless the new one can never hold.

    Scenario: A test is compiled on one platform only
      Given the test file at base:
        """swift
        @Test func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        #if os(macOS)
        @Test func total() { #expect(ledger.total == 3) }
        #endif
        """
      When the tests are classified
      Then the change classes are:
        | test                | class    | marker                  |
        | LedgerTests/total() | silenced | conditional-compilation |

    Scenario Outline: The condition of an #if becomes <condition>
      Given the test file at base:
        """swift
        #if DEBUG
        @Test func total() { #expect(ledger.total == 3) }
        #endif
        """
      And the test file at head:
        """swift
        #if <condition>
        @Test func total() { #expect(ledger.total == 3) }
        #endif
        """
      When the tests are classified
      Then the change classes are:
        | test                | class   | marker   |
        | LedgerTests/total() | <class> | <marker> |

      Examples: One that never holds
        | condition | class    | marker       |
        | false     | silenced | compiled-out |

      Examples: One that may
        | condition | class            | marker |
        | os(macOS) | support-affected |        |

  Rule: Only what the pull request adds counts

    Scenario Outline: A test that was already disabled <change>
      Given the test file at base:
        """swift
        @Test(.disabled("slow")) func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        <head>
        """
      When the tests are classified
      Then the change classes are:
        | test                | class   | marker | cause   |
        | LedgerTests/total() | <class> |        | <cause> |

      Examples:
        | change               | head                                                                  | class              | cause                                     |
        | is enabled           | @Test func total() { #expect(ledger.total == 3) }                     | support-affected   | trait Tests/LedgerTests/LedgerTests.swift |
        | gets another reason  | @Test(.disabled("flaky")) func total() { #expect(ledger.total == 3) } | support-affected   | trait Tests/LedgerTests/LedgerTests.swift |
        | has its check loosened | @Test(.disabled("slow")) func total() { #expect(ledger.total <= 3) }  | modified-assertive |                                           |

    # It never ran, so nothing can silence it, also when the new trait has a marker that the old one didn't (E147).
    Scenario: A test that was switched off now runs on a condition
      Given the test file at base:
        """swift
        @Test(.disabled("slow")) func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test(.enabled(if: isNightly)) func total() { #expect(ledger.total == 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class            | marker | cause                                     |
        | LedgerTests/total() | support-affected |        | trait Tests/LedgerTests/LedgerTests.swift |

    # The marker was there before, but the test ran where the condition let it, and now it runs nowhere (E147).
    Scenario Outline: A test that ran on a condition is <change>
      Given the test file at base:
        """swift
        @Test(.disabled(if: isLinux)) func total() { #expect(ledger.total == 3) }
        """
      And the test file at head:
        """swift
        @Test(<trait>) func total() { #expect(ledger.total == 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class   | marker   | cause                                     |
        | LedgerTests/total() | <class> | <marker> | trait Tests/LedgerTests/LedgerTests.swift |

      Examples:
        | change                      | trait                | class            | marker   |
        | switched off for good       | .disabled("flaky")   | silenced         | disabled |
        | switched off on another one | .disabled(if: isMac) | support-affected |          |

    # Each one is counted, so a second hides something the first didn't (D4).
    Scenario: A test with a known issue gets a second one
      Given the test file at base:
        """swift
        @Test func total() {
            withKnownIssue { #expect(ledger.total == 3) }
            #expect(ledger.count == 1)
        }
        """
      And the test file at head:
        """swift
        @Test func total() {
            withKnownIssue { #expect(ledger.total == 3) }
            withKnownIssue { #expect(ledger.count == 1) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class    | marker           |
        | LedgerTests/total() | silenced | with-known-issue |

    # It adds no marker, but a check that fails inside the braces doesn't fail the test. So the test isn't silenced, and
    # its assertions are looser (D12).
    Scenario: A check moves into the known issue that is already there
      Given the test file at base:
        """swift
        @Test func total() {
            withKnownIssue { #expect(ledger.total == 3) }
            #expect(ledger.count == 1)
        }
        """
      And the test file at head:
        """swift
        @Test func total() {
            withKnownIssue {
                #expect(ledger.total == 3)
                #expect(ledger.count == 1)
            }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class              | direction | reason                          |
        | LedgerTests/total() | modified-assertive | looser    | assertion now in withKnownIssue |

    # An intermittent known issue is allowed not to happen, so the test passes either way.
    Scenario: A known issue becomes intermittent
      Given the test file at base:
        """swift
        @Test func total() { withKnownIssue { #expect(ledger.total == 3) } }
        """
      And the test file at head:
        """swift
        @Test func total() { withKnownIssue(isIntermittent: true) { #expect(ledger.total == 3) } }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class    | marker                        |
        | LedgerTests/total() | silenced | with-known-issue-intermittent |

    # It took no check away, so it is new. The runner reports it as skipped, and the rules judge that (N5).
    Scenario: A new test is disabled from the start
      Given the test file at base:
        """swift
        @Test func count() { #expect(ledger.count == 1) }
        """
      And the test file at head:
        """swift
        @Test func count() { #expect(ledger.count == 1) }
        @Test(.disabled("slow")) func total() { #expect(ledger.total == 3) }
        """
      When the tests are classified
      Then the change classes are:
        | test                | class     | marker |
        | LedgerTests/count() | unchanged |        |
        | LedgerTests/total() | new       |        |

  Rule: A test the runner no longer finds is silenced if its function is still in its suite, and dropped if not

    TD-Review knows the function by its body, or by its name: the same one, the old one without its `test` (testTotal, now
    total), or one that contains the old one, such as DISABLED_total(). One that was edited and given an unrelated name
    is dropped (D6). A test whose file the manifest now excludes, or that moved out of every target, is silenced too,
    which no scenario shows.

    # Without @Test the function counts as a helper, and a helper added to a target makes the target's other tests
    # support-affected, in this suite or not (D9).
    Scenario: A test in a suite loses its @Test
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func count() { #expect(ledger.count == 1) }
            @Test func total() { #expect(ledger.total == 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func count() { #expect(ledger.count == 1) }
            func total() { #expect(ledger.total == 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class            | marker                 |
        | LedgerTests.LedgerTests/count() | support-affected |                        |
        | LedgerTests.LedgerTests/total() | silenced         | no-longer-discoverable |

    Scenario: A test is commented out
      Given the test file at base:
        """swift
        struct LedgerTests {
            @Test func count() { #expect(ledger.count == 1) }
            @Test func total() { #expect(ledger.total == 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerTests {
            @Test func count() { #expect(ledger.count == 1) }
            // @Test func total() { #expect(ledger.total == 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                            | class     | marker |
        | LedgerTests.LedgerTests/count() | unchanged |        |
        | LedgerTests.LedgerTests/total() | dropped   |        |

    # The function is still there, as in the first scenario, but TD-Review looks for it only in a type that has another
    # @Test or is a @Suite (D6). D6 doesn't say whether these should be silenced too.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario Outline: A test <where> loses its @Test
      Given the test file at base:
        """swift
        <base>
        """
      And the test file at head:
        """swift
        <head>
        """
      When the tests are classified
      Then the change classes are:
        | test   | class   | marker |
        | <test> | dropped |        |

      Examples:
        | where                     | base                                                                     | head                                                               | test                            |
        | outside any suite         | @Test func total() { #expect(ledger.total == 3) }                        | func total() { #expect(ledger.total == 3) }                        | LedgerTests/total()             |
        | that is alone in its type | struct LedgerTests { @Test func total() { #expect(ledger.total == 3) } } | struct LedgerTests { func total() { #expect(ledger.total == 3) } } | LedgerTests.LedgerTests/total() |

    # XCTest finds a method through the Objective-C runtime, which doesn't have a private one, and it runs only those that
    # return nothing (E130). So the function keeps its name and its check, but nothing calls it. As above, it counts as
    # a helper now.
    Scenario Outline: An XCTest method is <changed>
      Given the test file at base:
        """swift
        final class LedgerTests: XCTestCase {
            func testCount() { XCTAssertEqual(ledger.count, 1) }
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      And the test file at head:
        """swift
        final class LedgerTests: XCTestCase {
            func testCount() { XCTAssertEqual(ledger.count, 1) }
            <head>
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                              | class            | marker                 |
        | LedgerTests.LedgerTests/testCount | support-affected |                        |
        | LedgerTests.LedgerTests/testTotal | silenced         | no-longer-discoverable |

      Examples:
        | changed                  | head                                                                       |
        | made private             | private func testTotal() { XCTAssertEqual(ledger.total, 3) }               |
        | given a value to return  | func testTotal() -> Bool { XCTAssertEqual(ledger.total, 3); return true }  |
        | hidden from Objective-C  | @nonobjc func testTotal() { XCTAssertEqual(ledger.total, 3) }              |

    Scenario: An XCTest method is made private and marked @objc, so XCTest still runs it
      Given the test file at base:
        """swift
        final class LedgerTests: XCTestCase {
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      And the test file at head:
        """swift
        final class LedgerTests: XCTestCase {
            @objc private func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                              | class     | marker |
        | LedgerTests.LedgerTests/testTotal | unchanged |        |

    Scenario: A test class is no longer an XCTestCase
      Given the test file at base:
        """swift
        final class LedgerTests: XCTestCase {
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      And the test file at head:
        """swift
        final class LedgerTests {
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                              | class    | marker                 |
        | LedgerTests.LedgerTests/testTotal | silenced | no-longer-discoverable |

    # The class has another name now, so its function is found by name and body together.
    Scenario Outline: A test class is renamed and is no longer an XCTestCase
      Given the test file at base:
        """swift
        final class LedgerTests: XCTestCase {
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      And the test file at head:
        """swift
        final class LedgerChecks {
            func testTotal() { <body> }
        }
        """
      When the tests are classified
      Then the change classes are:
        | test                              | class   | marker   |
        | LedgerTests.LedgerTests/testTotal | <class> | <marker> |

      Examples:
        | body                            | class    | marker                 |
        | XCTAssertEqual(ledger.total, 3) | silenced | no-longer-discoverable |
        | XCTAssertEqual(ledger.total, 4) | dropped  |                        |

    # The function is a step of another test now, so its check still runs.
    Scenario: A new test calls the function of a test whose class is gone
      Given the test file at base:
        """swift
        final class LedgerTests: XCTestCase {
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        """
      And the test file at head:
        """swift
        struct LedgerChecks {
            func testTotal() { XCTAssertEqual(ledger.total, 3) }
        }
        @Test func ledgerHolds() { LedgerChecks().testTotal() }
        """
      When the tests are classified
      Then the change classes are:
        | test                              | class   | marker |
        | LedgerTests.LedgerTests/testTotal | dropped |        |
        | LedgerTests/ledgerHolds()         | new     |        |
