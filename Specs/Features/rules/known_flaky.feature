Feature: Tests on the known-flaky list

  Some tests fail now and then whatever the code does. A repository can name them under `known_flaky` in its
  `.td-review.yml` (CF-2). TD-Review still runs them, but a change in what one of them does is a note, and isn't counted
  as a changed outcome. TD-Review reads the list and never adds to it. These scenarios start after the tests have run.

  Rule: When a listed test's outcome changes, its finding becomes a note

    Scenario: Two tests start to fail, and one is listed
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - LedgerTests/add()
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/add()   | unchanged | PASS | FAIL@A |
        | LedgerTests/total() | unchanged | PASS | FAIL@A |
      When the run is judged
      Then the tests' findings are:
        | test                | finding                                   | level      |
        | LedgerTests/add()   | Known flaky (CF-2): U2 Regression demoted | note       |
        | LedgerTests/total() | U2 Regression                             | suspicious |
      And the headline says "1 of 2 tests change outcome between old and new code (1 suspicious)."
      And the headline says "2 tests fail on the new code: LedgerTests/total(), LedgerTests/add()"
      And the headline says "1 test on the known-flaky list would otherwise be suspicious or above: LedgerTests/add() (U2 Regression) · passing or failing alike in all 3 runs"
      And the provenance says "known-flaky list (CF-2): 1 test(s) listed; 1 change(s) of outcome read as notes and are not counted in k"

    Scenario: A listed test is fixed
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - LedgerTests/add()
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                  | class     | R00    | R11  |
        | LedgerTests/add()     | unchanged | FAIL@A | PASS |
        | LedgerTests/remove()  | unchanged | PASS   | PASS |
        | LedgerTests/convert() | unchanged | PASS   | PASS |
        | LedgerTests/parse()   | unchanged | PASS   | PASS |
        | LedgerTests/total()   | unchanged | PASS   | PASS |
      When the run is judged
      Then the tests' findings are:
        | test                  | finding                                       | level   |
        | LedgerTests/add()     | Known flaky (CF-2): U3 Incidental fix demoted | note    |
        | LedgerTests/remove()  | U1 Held                                       | neutral |
        | LedgerTests/convert() | U1 Held                                       | neutral |
        | LedgerTests/parse()   | U1 Held                                       | neutral |
        | LedgerTests/total()   | U1 Held                                       | neutral |

    # The finding it would have had stays on record, so the JSON report has both. A real regression in a listed test
    # reads this way too, for as long as the test is listed (CF-2).
    Scenario Outline: A listed <class> test that would read <finding>
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - LedgerTests/add()
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test              | class   | R00   | R10   | R01   | R11   |
        | LedgerTests/add() | <class> | <R00> | <R10> | <R01> | <R11> |
      When the run is judged
      Then the tests' findings are:
        | test              | finding                               | level | recorded   |
        | LedgerTests/add() | Known flaky (CF-2): <finding> demoted | note  | <recorded> |
      And the headline says "0 of 1 tests change outcome between old and new code."

      Examples: A more severe finding
        | class     | R00  | R10    | R01  | R11    | finding                                | recorded        |
        | unchanged | PASS |        |      | CRASH  | U2 Regression                          | U2, known-flaky |
        | new       |      |        | PASS | FAIL@A | N4 Red new test                        | N4, known-flaky |
        | dropped   | PASS | FAIL@A |      |        | X1 Deleted (silenced) instead of fixed | X1, known-flaky |

      Examples: A milder one
        | class | R00 | R10 | R01    | R11  | finding                | recorded        |
        | new   |     |     | FAIL@A | PASS | N1 Demonstrates change | known-flaky, N1 |

  Rule: A listed test whose outcome didn't change keeps its finding

    Being on the list is no finding in itself. A finding the report shows says that its test is listed.

    # A result that settles nothing, such as SKIPPED, is no change of outcome (FI-10), so the test's own finding stands.
    Scenario Outline: R00 <R00> and R11 <R11>
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - LedgerTests/add()
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test              | class     | R00   | R11   |
        | LedgerTests/add() | unchanged | <R00> | <R11> |
      When the run is judged
      Then the tests' findings are:
        | test              | finding   | level   | note   |
        | LedgerTests/add() | <finding> | <level> | <note> |
      And the provenance says "known-flaky list (CF-2): 1 test(s) listed; 0 change(s) of outcome read as notes and are not counted in k"

      Examples:
        | R00  | R11        | finding                       | level         | note               |
        | PASS | PASS       | U1 Held                       | neutral       |                    |
        | PASS | FLAKY(2/3) | Indeterminate: R11 FLAKY(2/3) | indeterminate | known-flaky (CF-2) |
        | PASS | SKIPPED    | U6 Newly skipped at runtime   | suspicious    | known-flaky (CF-2) |

  Rule: A change in a listed test is no evidence about the run

    Scenario: A listed test moves in a test-only pull request
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - LedgerTests/add()
        """
      And the pull request changes Tests/LedgerTests/LedgerTests.swift
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/add()   | unchanged | PASS | FAIL@A |
        | LedgerTests/total() | unchanged | PASS | PASS   |
      When the run is judged
      Then the run's findings are:
        | rule | level   |
        | C3   | neutral |

    # Without the list these three would be a wide blast radius (C4).
    Scenario: One of three tests outside the changed modules is listed
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - InvoiceTests/print()
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target  | modules |
        | InvoiceTests | Invoice |
      And the tests are:
        | test                  | class     | R00  | R11    |
        | InvoiceTests/due()    | unchanged | PASS | FAIL@A |
        | InvoiceTests/number() | unchanged | PASS | FAIL@A |
        | InvoiceTests/print()  | unchanged | PASS | FAIL@A |
      When the run is judged
      Then the run has no findings

    # A test that fails on the old code and passes on the new one demonstrates the change (N1). This one may have
    # done so by chance.
    Scenario: The only new test is listed
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - LedgerTests/add()
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test              | class | R01    | R11  |
        | LedgerTests/add() | new   | FAIL@A | PASS |
      When the run is judged
      Then the headline says "lead: no discriminating or flipped tests: hunk view first"

    # One listed test is enough here to call the base broken, as more than 20% of the tests that ran on it fail
    # (EX-13). So total() is not compared, and its regression is not reported. EX-13 doesn't say whether the share
    # should leave listed tests out.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario: A listed test's failure on the base counts towards a broken base
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - LedgerTests/add()
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                 | class     | R00    | R11    |
        | LedgerTests/add()    | unchanged | FAIL@A | PASS   |
        | LedgerTests/remove() | unchanged | PASS   | PASS   |
        | LedgerTests/total()  | unchanged | PASS   | FAIL@A |
      When the run is judged
      Then the headline says "Base broken (B1): 1 of 3 tests are red on the base (more than 20%); no change of outcome is counted"

  Rule: A test is listed by the name the report prints

    # The list is the base commit's (E57), so it has the name the test had there. Listing the new name works too.
    Scenario Outline: The pull request renames a test, and the list has <listed>
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - <listed>
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | test at base      | class     | R00  | R11    |
        | LedgerTests/total() | LedgerTests/sum() | unchanged | PASS | FAIL@A |
      When the run is judged
      Then the tests' findings are:
        | test                | finding                                   |
        | LedgerTests/total() | Known flaky (CF-2): U2 Regression demoted |

      Examples:
        | listed              |
        | LedgerTests/sum()   |
        | LedgerTests/total() |

    # A name must match whole. One that matches no test may be a slip, or a test removed long ago, so the report
    # names it.
    Scenario Outline: The list has <listed>, which no test is called
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - <listed>
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/total() | unchanged | PASS | FAIL@A |
      When the run is judged
      Then the tests' findings are:
        | test                | finding       |
        | LedgerTests/total() | U2 Regression |
      And the provenance says "known-flaky list (CF-2): no row has <listed>"

      Examples:
        | listed            |
        | total()           |
        | LedgerTests/total |
        | LedgerTests       |

    Scenario: Nothing is listed
      Given no .td-review.yml
      And the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                | class     | R00  | R11  |
        | LedgerTests/total() | unchanged | PASS | PASS |
      When the run is judged
      Then the provenance says "known-flaky list (CF-2): none configured; no transition is demoted"

  Rule: Unless `--config` names a file, a pull request that edits the list is judged with the old one and gets a warning

    # A new entry counts once it is merged (E57), and from then on a real failure of that test is only a note. So the
    # moment to object is now, and the report names the test and what it did (E128): totals() passed on both codes and
    # doesn't look flaky.
    Scenario: Putting a passing test on the known-flaky list gives a warning that names the test
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
        """
      And .td-review.yml at head is:
        """yaml
        known_flaky:
          - LedgerTests/totals()
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R11  |
        | LedgerTests/totals() | PASS | PASS |
      When the pull request is judged
      Then the report has the lines:
        """
        warning: the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is merged, or now with --config
        warning: the PR puts 1 test on the known-flaky list, so once it is merged a regression there is only a note (CF-2); here, old code → new code: LedgerTests/totals() (PASS → PASS)
        """
      And the tests' findings are:
        | test                 | finding | level   |
        | LedgerTests/totals() | U1 Held | neutral |
      And the provenance says "known-flaky list (CF-2): none configured; no transition is demoted"

    Scenario: The pull request takes a test off the list
      Given Sources/Ledger/Ledger.swift at base is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
        """
      And Sources/Ledger/Ledger.swift at head is:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(1, +) }
        """
      And .td-review.yml at base is:
        """yaml
        known_flaky:
          - LedgerTests/totals()
        """
      And .td-review.yml at head is:
        """yaml
        known_flaky: []
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import Ledger

        @Test func totals() { #expect(total([1, 2]) == 3) }
        """
      And the tests give:
        | test                 | R00  | R11    |
        | LedgerTests/totals() | PASS | FAIL@A |
      When the pull request is judged
      Then the report has the lines:
        """
        1 test fails on the new code: LedgerTests/totals()
        1 test on the known-flaky list would otherwise be suspicious or above: LedgerTests/totals() (U2 Regression) · passing or failing alike in all 3 runs
        """
      And the report has the lines:
        """
        warning: the PR takes 1 test off the known-flaky list, so once it is merged a change there is a finding again (CF-2); here, old code → new code: LedgerTests/totals() (PASS → FAIL@A)
        """
