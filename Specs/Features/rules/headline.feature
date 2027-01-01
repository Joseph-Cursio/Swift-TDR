Feature: What the report opens with

  The first lines of a report (RP-2) sum up the whole run: how many tests changed outcome, how many have their
  main finding at each level, what the new and edited tests show, and whether the tests or the changed code is worth
  reading first. They are counts and never a score, and each says less than it may seem to.

  Rule: A test counts as changed when it passes on one code and fails on the other

    Good news and bad news both count, so the number is split by level (FI-10). Three kinds of test are left out: one
    on the known-flaky list (rules/known_flaky), one whose result depends on which other tests ran
    (rules/classifier_contradiction), and one that only its new support makes tell the two codes apart (S4, below).

    # total() broke, and add() shows that the change works. The new parse() doesn't compile on the old code, so there
    # is nothing to compare it with.
    Scenario: A regression, a new test that demonstrates the change, and a test of a new function
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                 | class     | R00  | R01       | R11    |
        | LedgerTests/total()  | unchanged | PASS |           | FAIL@A |
        | LedgerTests/add()    | new       |      | FAIL@A    | PASS   |
        | LedgerTests/parse()  | new       |      | DNC(unit) | PASS   |
        | LedgerTests/name()   | unchanged | PASS |           | PASS   |
        | LedgerTests/remove() | unchanged | PASS |           | PASS   |
      When the run is judged
      Then the headline says "2 of 5 tests change outcome between old and new code (1 suspicious · 1 expected)."
      And the headline says "1 suspicious · 1 uninformative · 1 expected · held: 2; whether they execute the change: unknown"

    # A finding can be suspicious and its test not counted, so "0 of 5" doesn't mean there is nothing to read.
    Scenario Outline: <finding> is no change of outcome
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                 | class     | R00   | R10   | R11   |
        | LedgerTests/total()  | <class>   | <R00> | <R10> | <R11> |
        | LedgerTests/add()    | unchanged | PASS  |       | PASS  |
        | LedgerTests/name()   | unchanged | PASS  |       | PASS  |
        | LedgerTests/parse()  | unchanged | PASS  |       | PASS  |
        | LedgerTests/remove() | unchanged | PASS  |       | PASS  |
      When the run is judged
      Then the tests' findings are:
        | test                 | finding   | level   |
        | LedgerTests/total()  | <finding> | <level> |
        | LedgerTests/add()    | U1 Held   | neutral |
        | LedgerTests/name()   | U1 Held   | neutral |
        | LedgerTests/parse()  | U1 Held   | neutral |
        | LedgerTests/remove() | U1 Held   | neutral |
      And the headline says "0 of 5 tests change outcome between old and new code."

      Examples: One result is neither a pass nor a failure
        | class     | R00  | R10 | R11        | finding                                      | level         |
        | unchanged | PASS |     | SKIPPED    | U6 Newly skipped at runtime                  | suspicious    |
        | unchanged | PASS |     | DNC(unit)  | U8 Unchanged test no longer compiles at head | suspicious    |
        | unchanged | PASS |     | FLAKY(2/3) | Indeterminate: R11 FLAKY(2/3)                | indeterminate |

      Examples: Both fail, or both pass
        | class     | R00    | R10  | R11   | finding                  | level |
        | unchanged | FAIL@A |      | CRASH | U5 Failure changed shape | note  |
        | dropped   | PASS   | PASS |       | X2 Redundant removal     | note  |

    # Each version of an edited test is compared with itself: the old one's R00 with R10, the new one's R01 with R11.
    Scenario Outline: An edited test whose <versions>
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                 | class          | R00   | R10   | R01   | R11   |
        | LedgerTests/total()  | modified-input | <R00> | <R10> | <R01> | <R11> |
        | LedgerTests/add()    | unchanged      | PASS  |       |       | PASS  |
        | LedgerTests/name()   | unchanged      | PASS  |       |       | PASS  |
        | LedgerTests/parse()  | unchanged      | PASS  |       |       | PASS  |
        | LedgerTests/remove() | unchanged      | PASS  |       |       | PASS  |
      When the run is judged
      Then the headline says "<headline>"

      Examples:
        | versions                                   | R00    | R10    | R01    | R11  | headline                                                             |
        | versions both change outcome               | PASS   | FAIL@A | FAIL@A | PASS | 1 of 5 tests change outcome between old and new code (1 verify).     |
        | old version alone changes outcome          | PASS   | FAIL@A | PASS   | PASS | 1 of 5 tests change outcome between old and new code (1 suspicious). |
        | versions disagree, but each has one result | FAIL@A | FAIL@A | PASS   | PASS | 0 of 5 tests change outcome between old and new code.                |

    # The new support makes the test tell the old code from the new. That may be a stronger test, or a fixture written
    # to fit the change, so it stays out until it is known which is more common (OQ-20).
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario: Only the new support tells the old code from the new
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the pull request changes Tests/LedgerTests/Helpers.swift
      And the tests are:
        | test                | class            | R00  | R10  | R01    | R11  |
        | LedgerTests/total() | support-affected | PASS | PASS | FAIL@A | PASS |
      When the run is judged
      Then the tests' findings are:
        | test                | finding                  | level |
        | LedgerTests/total() | S4 Support discriminates | note  |
      And the headline says "0 of 1 tests change outcome between old and new code."

    # Tier 0 runs only R00 and R11: the old tests on the old code, and the new tests on the new. Only an unchanged test
    # is the same in both, so no other is compared. The others are in the total all the same (E19), and the next line
    # counts these two as indeterminate.
    Scenario: The run is at a tier that can't compare a test
      Given the run is at tier 0
      And the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                 | class     | R00  | R11  |
        | LedgerTests/add()    | new       |      | PASS |
        | LedgerTests/remove() | dropped   | PASS |      |
        | LedgerTests/total()  | unchanged | PASS | PASS |
      When the run is judged
      Then the headline says "0 of 3 tests change outcome between old and new code."
      And the headline says "2 indeterminate · held: 1; whether they execute the change: unknown"

  Rule: A held test passed on both codes, and that is all it says

    Whether it ran the changed code is unknown, because TD-Review collects no coverage yet.

    # Under XCTest a skipped test reads as a pass (E9), so the line says how many may have been skipped.
    Scenario: Some of the tests are XCTest tests
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                              | class     | framework | R00  | R11  |
        | LedgerTests.LedgerTests/testName  | unchanged | xctest    | PASS | PASS |
        | LedgerTests.LedgerTests/testTotal | unchanged | xctest    | PASS | PASS |
        | LedgerTests/add()                 | unchanged |           | PASS | PASS |
      When the run is judged
      Then the headline says "held: 3 (2 passed-or-skipped); whether they execute the change: unknown"

  Rule: Each new or edited test is counted once, by what it shows about the change

    The line names the rules behind each count (TQ-1), and leaves out a count of 0.

    Scenario Outline: A new test that reads <R01> on the old code and <R11> on the new
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class | R01   | R11   |
        | LedgerTests/total() | new   | <R01> | <R11> |
      When the run is judged
      Then the headline says "Test quality: new/modified tests: 1 of 1 <shows>"

      Examples:
        | R01         | R11        | shows                        |
        | FAIL@A      | PASS       | discriminate (N1)            |
        | PASS        | PASS       | pass on old code too (N3)    |
        | DNC(unit)   | PASS       | no before-evidence (N2)      |
        | FAIL(setup) | PASS       | no before-evidence (N1i)     |
        | FAIL@A      | FAIL@A     | red or silenced at head (N4) |
        | PASS        | SKIPPED    | red or silenced at head (N5) |
        | FAIL@A      | FLAKY(2/3) | indeterminate (gated)        |

    # If its old version passed on the old code and still compiles on the new, an edited test discriminates when its new
    # version fails on the old code.
    Scenario Outline: An edited test that reads <shows>
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                 | class          | R00   | R10   | R01   | R11  |
        | LedgerTests/total()  | modified-input | <R00> | <R10> | <R01> | PASS |
        | LedgerTests/add()    | unchanged      | PASS  |       |       | PASS |
        | LedgerTests/name()   | unchanged      | PASS  |       |       | PASS |
        | LedgerTests/parse()  | unchanged      | PASS  |       |       | PASS |
        | LedgerTests/remove() | unchanged      | PASS  |       |       | PASS |
      When the run is judged
      Then the headline says "Test quality: new/modified tests: 1 of 1 <shows>"

      Examples:
        | R00    | R10       | R01    | shows                         |
        | PASS   | FAIL@A    | FAIL@A | discriminate (M3)             |
        | PASS   | PASS      | FAIL@A | discriminate (M5)             |
        | PASS   | PASS      | PASS   | pass on old code too (M2)     |
        | PASS   | FAIL@A    | PASS   | loosened to pass (M4)         |
        | FAIL@A | FAIL@A    | PASS   | edited while red on base (M6) |
        | PASS   | DNC(unit) | PASS   | indeterminate (M8)            |

    # The counts add up to the number of new and edited tests, which only the first one names. The removed test isn't
    # among them.
    Scenario: Several new and edited tests, and one removed
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                 | class          | R00  | R10  | R01       | R11  |
        | LedgerTests/add()    | new            |      |      | FAIL@A    | PASS |
        | LedgerTests/name()   | new            |      |      | PASS      | PASS |
        | LedgerTests/parse()  | new            |      |      | DNC(unit) | PASS |
        | LedgerTests/total()  | modified-input | PASS | PASS | PASS      | PASS |
        | LedgerTests/remove() | dropped        | PASS | PASS |           |      |
      When the run is judged
      Then the headline says "Test quality: new/modified tests: 1 of 4 discriminate (N1) · 2 pass on old code too (N3, M2) · 1 no before-evidence (N2) · guarantees removed: 1 (X2)"

    Scenario: No test is new or edited, and one is removed
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                 | class     | R00  | R10    | R11  |
        | LedgerTests/remove() | dropped   | PASS | FAIL@A |      |
        | LedgerTests/total()  | unchanged | PASS |        | PASS |
      When the run is judged
      Then the headline says "Test quality: no new or modified tests: any test-first reading rests on unchanged tests only · guarantees removed: 1 (X1)"

  Rule: The table of tests comes first only if at least one test counts as changed

    Otherwise the changed code does, as the tests say little about it (TQ-6). The last line says which, and why.

    Scenario: A new test demonstrates the change, and another test broke
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R01    | R11    |
        | LedgerTests/add()   | new       |      | FAIL@A | PASS   |
        | LedgerTests/total() | unchanged | PASS |        | FAIL@A |
      When the run is judged
      Then the headline says "lead: 1 discriminating test (N1) · 1 flipped (U2): per-test table first"

    # Neither test counts as changed, though one of the findings is suspicious.
    Scenario: The new test passes without the change, and another test is now skipped
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                | class     | R00  | R01  | R11     |
        | LedgerTests/add()   | new       |      | PASS | PASS    |
        | LedgerTests/total() | unchanged | PASS |      | SKIPPED |
      When the run is judged
      Then the headline says "lead: no discriminating or flipped tests: hunk view first"

  Rule: When the old or the new code can't be relied on, the report says so first and counts no change

    # A base test that already fails on the old code can't show that the change broke it. When more than 20% of the
    # base's tests do, no result is compared (EX-13). A skipped test didn't run, so it isn't in the total: this is 1 of
    # 4, and with a fifth that passes it would be 20%, which is still fine.
    Scenario: Too many tests fail on the old code
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                 | class     | R00     | R11     |
        | LedgerTests/add()    | unchanged | FAIL@A  | FAIL@A  |
        | LedgerTests/name()   | unchanged | PASS    | PASS    |
        | LedgerTests/parse()  | unchanged | PASS    | PASS    |
        | LedgerTests/remove() | unchanged | SKIPPED | SKIPPED |
        | LedgerTests/total()  | unchanged | PASS    | FAIL@A  |
      When the run is judged
      Then the headline says "Base broken (B1): 1 of 4 tests are red on the base (more than 20%); no change of outcome is counted"
      And the headline says "lead: base broken (B1), no change of outcome counted: hunk view first"

    # R10 uses R11's build, so neither has a result.
    Scenario: The new code doesn't build
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the head revision does not build
      And the tests are:
        | test                | class     | R00  | R11         |
        | LedgerTests/total() | unchanged | PASS | DNC(target) |
      When the run is judged
      Then the headline says "Head build failed (R10, R11 build-failed): Sources/Ledger/Ledger.swift does not build; no change of outcome is counted"
      And the headline says "lead: head build failed, no change of outcome counted: hunk view first"
