Feature: Which results are run again

  A test that passes on the old code and fails on the new may only be flaky. So revid runs such a test again (EX-5),
  each time alone in a process of its own, before it calls the difference a finding. Each of the
  two results then comes from three runs, unless `repeat` or `--repeat` says otherwise (`--repeat-hybrid` for R01 and
  R10 alone). This checks a difference that was seen. It doesn't look for flaky tests, and three equal results don't
  prove that a test is stable, so the report still marks the difference `unconfirmed (parallel)`: revid doesn't yet
  run the same tests again one after another (EX-7).

  Rule: A result is run again when the test passes on one code and fails on the other

    # The runs after the first agree with it unless the scenario says what they give.
    Scenario: A test starts to fail, and keeps failing
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/add()   | unchanged | PASS | PASS   |
        | LedgerTests/total() | unchanged | PASS | FAIL@A |
      When the run is judged
      Then the tests run again are:
        | test                | cells    |
        | LedgerTests/total() | R00, R11 |
      And the tests' findings are:
        | test                | finding       | level      |
        | LedgerTests/add()   | U1 Held       | neutral    |
        | LedgerTests/total() | U2 Regression | suspicious |

    Scenario Outline: The two results that are compared for a <class> test
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class   | R00   | R10   | R01   | R11   |
        | LedgerTests/total() | <class> | <R00> | <R10> | <R01> | <R11> |
      When the run is judged
      Then the tests run again are:
        | test                | cells   |
        | LedgerTests/total() | <cells> |

      Examples:
        | class   | R00  | R10    | R01    | R11  | cells    |
        | new     |      |        | FAIL@A | PASS | R01, R11 |
        | dropped | PASS | FAIL@A |        |      | R00, R10 |

    # A result that mixes old and new decides more, so any failure beside it has it run again, with the result it is
    # compared with. Here R00 and R10 agree, and so do R01 and R11.
    Scenario: An edited test fails in its old version and passes in its new one
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                 | class          | R00    | R10    | R01  | R11  |
        | LedgerTests/total()  | modified-input | FAIL@A | FAIL@A | PASS | PASS |
        | LedgerTests/add()    | unchanged      | PASS   |        |      | PASS |
        | LedgerTests/name()   | unchanged      | PASS   |        |      | PASS |
        | LedgerTests/parse()  | unchanged      | PASS   |        |      | PASS |
        | LedgerTests/remove() | unchanged      | PASS   |        |      | PASS |
      When the run is judged
      Then the tests run again are:
        | test                | cells              |
        | LedgerTests/total() | R00, R01, R10, R11 |

  Rule: When the runs don't agree on pass or fail, the result is FLAKY and settles nothing

    `FLAKY(2/3)` is two failures in three runs.

    Scenario Outline: The new code gives FAIL@A, <second>, <third>
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/total() | unchanged | PASS | FAIL@A |
      And the runs after the first give:
        | test                | cell | second   | third   |
        | LedgerTests/total() | R11  | <second> | <third> |
      When the run is judged
      Then the tests' findings are:
        | test                | finding                     | level         |
        | LedgerTests/total() | Indeterminate: R11 <result> | indeterminate |
      And the headline says "0 of 1 tests change outcome between old and new code."

      Examples:
        | second | third  | result     |
        | PASS   | FAIL@A | FLAKY(2/3) |
        | PASS   | PASS   | FLAKY(1/3) |

    # The regression may be real, but a test that also fails on the old code can't show it.
    Scenario: The old code fails when it is run again
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/total() | unchanged | PASS | FAIL@A |
      And the runs after the first give:
        | test                | cell | second | third |
        | LedgerTests/total() | R00  | FAIL@A | PASS  |
      When the run is judged
      Then the tests' findings are:
        | test                | finding                       | level         |
        | LedgerTests/total() | Indeterminate: R00 FLAKY(1/3) | indeterminate |

    Scenario: A new test that seemed to demonstrate the change
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test              | class | R01    | R11  |
        | LedgerTests/add() | new   | FAIL@A | PASS |
      And the runs after the first give:
        | test              | cell | second | third  |
        | LedgerTests/add() | R01  | PASS   | FAIL@A |
      When the run is judged
      Then the tests' findings are:
        | test              | finding                       | level         |
        | LedgerTests/add() | Indeterminate: R01 FLAKY(2/3) | indeterminate |
      And the headline says "Test quality: new/modified tests: 1 of 1 indeterminate (gated)"

  Rule: Runs that all fail agree, however they fail

    Scenario: The test fails, then crashes, then hangs
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/total() | unchanged | PASS | FAIL@A |
      And the runs after the first give:
        | test                | cell | second | third   |
        | LedgerTests/total() | R11  | CRASH  | TIMEOUT |
      When the run is judged
      Then the tests' findings are:
        | test                | finding       | level      |
        | LedgerTests/total() | U2 Regression | suspicious |

  Rule: A run that neither passes nor fails is left out

    # Two runs count here, so the result says two and not three.
    Scenario: One of the runs is skipped
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/total() | unchanged | PASS | FAIL@A |
      And the runs after the first give:
        | test                | cell | second  | third |
        | LedgerTests/total() | R11  | SKIPPED | PASS  |
      When the run is judged
      Then the tests' findings are:
        | test                | finding                       |
        | LedgerTests/total() | Indeterminate: R11 FLAKY(1/2) |

    # The first result stands, though no later run gave one to compare it with, and the report doesn't say so. E20
    # leaves such runs out and doesn't say what follows when none is left.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario: No run after the first gives a result
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/total() | unchanged | PASS | FAIL@A |
      And the runs after the first give:
        | test                | cell | second  | third   |
        | LedgerTests/total() | R11  | SKIPPED | SKIPPED |
      When the run is judged
      Then the tests' findings are:
        | test                | finding       | level      |
        | LedgerTests/total() | U2 Regression | suspicious |

  Rule: No other result is run again to check it

    After a crash revid also reruns tests to find the one that caused it. That is a separate matter (rules/whole_run).

    Scenario Outline: An unchanged test gives <R00> and <R11>
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                 | class     | R00   | R11   |
        | LedgerTests/total()  | unchanged | <R00> | <R11> |
        | LedgerTests/add()    | unchanged | PASS  | PASS  |
        | LedgerTests/name()   | unchanged | PASS  | PASS  |
        | LedgerTests/parse()  | unchanged | PASS  | PASS  |
        | LedgerTests/remove() | unchanged | PASS  | PASS  |
      When the run is judged
      Then no test is run again

      # A flaky test that happens to pass on both codes stays unnoticed.
      Examples:
        | R00    | R11     |
        | PASS   | PASS    |
        | PASS   | SKIPPED |
        | FAIL@A | FAIL@A  |

    # The finding says the failure changed, and rests on one run of each. Whether to run these again is a question for
    # the PRD: https://github.com/Joseph-Cursio/Swift-TDR/issues/33.
    @undecided
    Scenario: A test fails on both codes, in different ways
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                 | class     | R00    | R11   |
        | LedgerTests/total()  | unchanged | FAIL@A | ERROR |
        | LedgerTests/add()    | unchanged | PASS   | PASS  |
        | LedgerTests/name()   | unchanged | PASS   | PASS  |
        | LedgerTests/parse()  | unchanged | PASS   | PASS  |
        | LedgerTests/remove() | unchanged | PASS   | PASS  |
      When the run is judged
      Then no test is run again

    # Nothing is compared with a broken base (EX-13), so there is no difference to check.
    Scenario: The base is broken
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00    | R11    |
        | LedgerTests/add()   | unchanged | FAIL@A | FAIL@A |
        | LedgerTests/total() | unchanged | PASS   | FAIL@A |
      When the run is judged
      Then no test is run again
