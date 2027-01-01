Feature: What a whole run says

  Most rules judge one test. The four here judge the run: what the pull request changed as a whole, which tests
  moved together, and whether a test process crashed. The report prints their findings on a line of their own,
  `Run:`, and never counts them as tests (E47).

  Rule: A pull request that changes no production code is marked as test-only

    Nothing is wrong with one. The mark tells the reader that every result was read on the same code (C3).

    Scenario Outline: Only <file> changed
      Given the pull request changes <file>
      And the tests are:
        | test                | class     | R00  | R11  |
        | LedgerTests/total() | unchanged | PASS | PASS |
      When the run is judged
      Then the run's findings are:
        | rule | level   | title        |
        | C3   | neutral | Test-only PR |

      Examples:
        | file                                  |
        | Tests/LedgerTests/LedgerTests.swift   |
        | Tests/LedgerTests/Fixtures/rates.json |
        | .td-review.yml                        |

    # A README, a CHANGELOG or a LICENSE at the package's root says something about the code and is no part of it
    # (E131). The mark says so, in case a test does read it.
    Scenario Outline: <file> changed too, and isn't counted
      Given the pull request changes Tests/LedgerTests/LedgerTests.swift
      And the pull request changes <file>
      And the tests are:
        | test                | class     | R00  | R11  |
        | LedgerTests/total() | unchanged | PASS | PASS |
      When the run is judged
      Then the run's findings are:
        | rule | level   | evidence                         |
        | C3   | neutral | a change to <name> isn't counted |

      Examples:
        | file         | name      |
        | README.md    | README    |
        | CHANGELOG.md | CHANGELOG |
        | LICENSE      | LICENSE   |

    # The manifest, the lock file and any other file TD-Review can't place may change what the production code does, so they
    # count as a production change (E47). Tests do read documents such as docs/rules.md.
    Scenario Outline: <file> changed too
      Given the pull request changes Tests/LedgerTests/LedgerTests.swift
      And the pull request changes <file>
      And the tests are:
        | test                | class     | R00  | R11  |
        | LedgerTests/total() | unchanged | PASS | PASS |
      When the run is judged
      Then the run has no findings

      Examples:
        | file                        |
        | Sources/Ledger/Ledger.swift |
        | Package.swift               |
        | Package.resolved            |
        | docs/rules.md               |
        | Examples/README.md          |

  Rule: In a test-only pull request, a test that passed and now fails, or the reverse, is suspicious

    The production code is the same on both sides, so only a change to the tests can have moved the result (C2).

    Scenario: A shared helper changed, and a failing test passes
      Given the pull request changes Tests/LedgerTests/Helpers.swift
      And the tests are:
        | test                  | class            | R00    | R10    | R01  | R11  |
        | LedgerTests/total()   | support-affected | FAIL@A | FAIL@A | PASS | PASS |
        | LedgerTests/add()     | unchanged        | PASS   |        |      | PASS |
        | LedgerTests/remove()  | unchanged        | PASS   |        |      | PASS |
        | LedgerTests/convert() | unchanged        | PASS   |        |      | PASS |
        | LedgerTests/parse()   | unchanged        | PASS   |        |      | PASS |
      When the run is judged
      Then the run's findings are:
        | rule | level      | title                           | evidence                                  | tests               |
        | C2   | suspicious | Test-only change moved outcomes | 1 test(s) read differently in R00 and R11 | LedgerTests/total() |
        | C3   | neutral    | Test-only PR                    |                                           |                     |

    Scenario: An edit makes a passing test fail
      Given the pull request changes Tests/LedgerTests/LedgerTests.swift
      And the tests are:
        | test                | class               | R00  | R10  | R01    | R11    |
        | LedgerTests/total() | modified-structural | PASS | PASS | FAIL@A | FAIL@A |
      When the run is judged
      Then the run's findings are:
        | rule | level      | tests               |
        | C2   | suspicious | LedgerTests/total() |
        | C3   | neutral    |                     |

    Scenario Outline: R00 <R00> and R11 <R11> is no move
      Given the pull request changes Tests/LedgerTests/LedgerTests.swift
      And the tests are:
        | test                  | class     | R00   | R11   |
        | LedgerTests/total()   | unchanged | <R00> | <R11> |
        | LedgerTests/add()     | unchanged | PASS  | PASS  |
        | LedgerTests/remove()  | unchanged | PASS  | PASS  |
        | LedgerTests/convert() | unchanged | PASS  | PASS  |
        | LedgerTests/parse()   | unchanged | PASS  | PASS  |
      When the run is judged
      Then the run's findings are:
        | rule | level   |
        | C3   | neutral |

      Examples: It passes, or fails, on both sides
        | R00    | R11   |
        | PASS   | XPASS |
        | FAIL@A | CRASH |

      Examples: One side settles nothing
        | R00     | R11        |
        | PASS    | FLAKY(2/3) |
        | SKIPPED | PASS       |

    # When more than 20% of the tests that ran on the base fail there, nothing is compared with it (EX-13), so
    # total() says nothing here, and TD-Review doesn't run R10 or R01. In the first scenario of this rule the share is
    # exactly 20%.
    Scenario: The base is broken
      Given the pull request changes Tests/LedgerTests/Helpers.swift
      And the tests are:
        | test                  | class            | R00    | R11    |
        | LedgerTests/total()   | support-affected | FAIL@A | PASS   |
        | LedgerTests/add()     | unchanged        | FAIL@A | FAIL@A |
        | LedgerTests/remove()  | unchanged        | PASS   | PASS   |
        | LedgerTests/convert() | unchanged        | PASS   | PASS   |
        | LedgerTests/parse()   | unchanged        | PASS   | PASS   |
      When the run is judged
      Then the run's findings are:
        | rule | level   |
        | C3   | neutral |

    # A regression is the test's own finding (U2). It says nothing about the run.
    Scenario: The production code changed too
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11    |
        | LedgerTests/total() | unchanged | PASS | FAIL@A |
      When the run is judged
      Then the run has no findings

  Rule: More than two changed outcomes in test targets that don't use the changed modules are suspicious

    A change that moves tests which don't depend on it reaches further than it looks (C4). The modules a target
    uses include those it uses through other targets. The number two is a placeholder until it can be configured.

    Scenario: Three
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target  | modules |
        | InvoiceTests | Invoice |
        | LedgerTests  | Ledger  |
      And the tests are:
        | test                  | class     | R00  | R11    |
        | InvoiceTests/due()    | unchanged | PASS | FAIL@A |
        | InvoiceTests/number() | unchanged | PASS | FAIL@A |
        | InvoiceTests/print()  | unchanged | PASS | CRASH  |
        | LedgerTests/total()   | unchanged | PASS | PASS   |
      When the run is judged
      Then the run's findings are:
        | rule | level      | title             | evidence                                                        | tests                                                           |
        | C4   | suspicious | Wide blast radius | 3 changed outcomes in test targets that reach no touched module | InvoiceTests/due(), InvoiceTests/number(), InvoiceTests/print() |

    Scenario Outline: Two, and <why the third doesn't count>
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target  | modules         |
        | InvoiceTests | Invoice         |
        | LedgerTests  | Ledger          |
        | ReportTests  | Invoice, Ledger |
      And the tests are:
        | test                  | class     | R00  | R11      |
        | InvoiceTests/due()    | unchanged | PASS | FAIL@A   |
        | InvoiceTests/number() | unchanged | PASS | FAIL@A   |
        | <third test>          | unchanged | PASS | <result> |
      When the run is judged
      Then the run has no findings

      Examples:
        | why the third doesn't count                     | third test           | result     |
        | a third that still passes                       | InvoiceTests/print() | PASS       |
        | a third whose result settles nothing            | InvoiceTests/print() | FLAKY(2/3) |
        | a third whose target uses the changed module    | LedgerTests/total()  | FAIL@A     |
        | a third whose target uses it and another module | ReportTests/pages()  | FAIL@A     |

    # TD-Review reads the targets from the text of Package.swift and never runs it for that (NFR-8). Only the build runs
    # it. When TD-Review can't read them, it doesn't know what each test target uses, and the report says that the rule
    # was left out.
    Scenario: The targets can't be read
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the targets can't be read from Package.swift
      And the tests are:
        | test                  | class     | R00  | R11    |
        | InvoiceTests/due()    | unchanged | PASS | FAIL@A |
        | InvoiceTests/number() | unchanged | PASS | FAIL@A |
        | InvoiceTests/print()  | unchanged | PASS | FAIL@A |
      When the run is judged
      Then the run has no findings
      And the provenance says "disabled (static arm): C4: no static manifest layout"

  Rule: A crash that no test causes on its own is a finding about the run

    After a test process crashes, TD-Review reruns the tests that were running in it (EX-9). If one crashes alone, the
    crash is its result. If none does, the crash belongs to the run (CR1): two tests may crash only together. They
    stay UNATTRIBUTED, because passing alone doesn't say what they did in that process. These scenarios start
    after the reruns.

    Scenario: Two tests crash together but not alone
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                 | class     | R00  | R11          |
        | LedgerTests/add()    | unchanged | PASS | UNATTRIBUTED |
        | LedgerTests/remove() | unchanged | PASS | UNATTRIBUTED |
        | LedgerTests/total()  | unchanged | PASS | PASS         |
      And a test process of R11 crashed while LedgerTests/add() and LedgerTests/remove() ran, and neither crashes alone
      When the run is judged
      Then the run's findings are:
        | rule | level | title              | evidence                                                                          | tests                                   |
        | CR1  | note  | Unreproduced crash | R11: a test process crashed; 2 tests running in it were rerun alone, none crashed | LedgerTests/add(), LedgerTests/remove() |

    Scenario: They do so on the old code as well
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                 | class     | R00          | R11          |
        | LedgerTests/add()    | unchanged | UNATTRIBUTED | UNATTRIBUTED |
        | LedgerTests/remove() | unchanged | UNATTRIBUTED | UNATTRIBUTED |
      And a test process of R00 crashed while LedgerTests/add() and LedgerTests/remove() ran, and neither crashes alone
      And a test process of R11 crashed while LedgerTests/add() and LedgerTests/remove() ran, and neither crashes alone
      When the run is judged
      Then the run's findings are:
        | rule | evidence                                                                          |
        | CR1  | R00: a test process crashed; 2 tests running in it were rerun alone, none crashed |
        | CR1  | R11: a test process crashed; 2 tests running in it were rerun alone, none crashed |

    # Every test has its result, so no test's line shows this crash.
    Scenario: A process crashes between tests
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the tests are:
        | test                | class     | R00  | R11  |
        | LedgerTests/total() | unchanged | PASS | PASS |
      And a test process of R11 crashed with no test running
      When the run is judged
      Then the run's findings are:
        | rule | level | evidence                                         | tests |
        | CR1  | note  | R11: a test process crashed with no test running |       |

    Scenario: A test that crashes alone has the crash as its own result
      Given the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test                | class     | R00  | R11   |
        | LedgerTests/add()   | unchanged | PASS | CRASH |
        | LedgerTests/total() | unchanged | PASS | PASS  |
      When the run is judged
      Then the run has no findings
