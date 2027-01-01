Feature: An edit that looked structural and wasn't

  TD-Review gives a test its change class before it runs anything. An edit that touches neither the assertions nor the
  inputs is structural, so the old and new versions should say the same of the same code. When the results show that
  they don't, the class was wrong, and TD-Review corrects it (CL-8). R00 and R01 are the old and new versions on the old
  code, R10 and R11 the same two on the new code.

  Rule: When the two versions disagree on the same code, the edit counts as a change to the assertions

    It isn't known which way they changed, so the direction is unknown. The flag tells a reader of the JSON report
    why this class isn't the one `td-review classify` gives.

    Scenario Outline: They disagree on <where>: R00 <R00>, R10 <R10>, R01 <R01>, R11 <R11>
      Given a modified-structural test
      And its cells are R00 <R00>, R10 <R10>, R01 <R01> and R11 <R11>
      When the row is judged
      Then the test is reported as:
        | class              | direction | flags                    |
        | modified-assertive | unknown   | classifier-contradiction |
      And it reads "<finding>"

      Examples:
        | where        | R00    | R10       | R01    | R11    | finding                      |
        | the old code | PASS   | PASS      | FAIL@A | PASS   | M5 Strengthened              |
        | the new code | PASS   | FAIL@A    | PASS   | PASS   | M4 Loosened to pass          |
        | the new code | PASS   | PASS      | PASS   | CRASH  | M9 Modified test red at head |
        | both         | PASS   | FAIL@A    | FAIL@A | PASS   | M3 Intended behaviour change |

      # The old version doesn't compile on the new code, so only the old code can tell the two apart.
      Examples: One code is enough
        | where        | R00    | R10       | R01    | R11    | finding                      |
        | the old code | FAIL@A | DNC(unit) | PASS   | PASS   | M8 API-forced edit           |

  Rule: When they agree on both, the edit stays structural

    # What changes from the old code to the new one is the code's doing, not the edit's.
    Scenario Outline: R00 <R00>, R10 <R10>, R01 <R01>, R11 <R11>
      Given a modified-structural test
      And its cells are R00 <R00>, R10 <R10>, R01 <R01> and R11 <R11>
      When the row is judged
      Then the test is reported as:
        | class               | direction | flags |
        | modified-structural |           |       |
      And it reads "<finding>"

      Examples:
        | R00    | R10    | R01    | R11    | finding                      |
        | PASS   | PASS   | PASS   | PASS   | M1 Test refactor             |
        | FAIL@A | PASS   | FAIL@A | PASS   | M7 Fixed, test also touched  |
        | PASS   | FAIL@A | PASS   | FAIL@A | M9 Modified test red at head |

      Examples: They fail, or pass, in different ways
        | R00  | R10    | R01  | R11   | finding                             |
        | PASS | FAIL@A | PASS | CRASH | M9 Modified test red at head        |
        | PASS | XPASS  | PASS | PASS  | U7 Known issue no longer reproduces |

  Rule: A result that settles nothing contradicts nothing

    Only a test that passed or failed can disagree. A flaky one would disagree with itself.

    Scenario Outline: <cell> <result>
      Given a modified-structural test
      And its cells are R00 PASS, R10 <R10>, R01 <R01> and R11 PASS
      When the row is judged
      Then the test is reported as:
        | class               | flags |
        | modified-structural |       |
      And it reads "<finding>"

      Examples:
        | cell | result      | R10        | R01         | finding                        |
        | R10  | FLAKY(2/3)  | FLAKY(2/3) | PASS        | Indeterminate: R10 FLAKY(2/3)  |
        | R10  | SKIPPED     | SKIPPED    | PASS        | Indeterminate: R10 SKIPPED     |
        | R01  | UNCONFIRMED | PASS       | UNCONFIRMED | Indeterminate: R01 UNCONFIRMED |
        | R01  | DNC(unit)   | PASS       | DNC(unit)   | M11 Extended to new API        |

    # Each version of an edited test runs on the old and the new code with the same selection of tests (EX-6). Here the
    # new version fails in that selection and passes when every test runs, so what ran beside it may be the cause.
    Scenario: The result depends on which tests ran
      Given a modified-structural test
      And its cells are R00 PASS, R10 PASS, R01 PASS and R11 FAIL@A
      And its R11 is PASS when every test runs
      When the row is judged
      Then the test is reported as:
        | class               | flags |
        | modified-structural |       |
      And it reads "Indeterminate: R11 selection-dependent (selection FAIL@A, full run PASS)"

    Scenario Outline: At tier 1 only the old code has both versions: R01 <R01>, R11 <R11>
      Given a modified-structural test
      And the run is at tier 1
      And its cells are R00 PASS, R01 <R01> and R11 <R11>
      When the row is judged
      Then the test is reported as:
        | class   | flags   |
        | <class> | <flags> |

      Examples:
        | R01    | R11    | class               | flags                    |
        | FAIL@A | PASS   | modified-assertive  | classifier-contradiction |
        | PASS   | FAIL@A | modified-structural |                          |

  Rule: No other class is corrected

    The two versions of a test whose assertions or inputs changed are expected to disagree.

    Scenario: The assertions changed
      Given a modified-assertive test
      And the edit to its assertions is looser
      And its cells are R00 PASS, R10 FAIL@A, R01 PASS and R11 PASS
      When the row is judged
      Then the test is reported as:
        | class              | direction | flags |
        | modified-assertive | looser    |       |

    Scenario: The inputs changed
      Given a modified-input test
      And its cells are R00 PASS, R10 PASS, R01 FAIL@A and R11 PASS
      When the row is judged
      Then the test is reported as:
        | class          | direction | flags |
        | modified-input |           |       |

  Rule: The correction changes nothing about which changed code the test names

    The link says where to look, and lets the test stand as evidence for that code (WL-1, E117).

    Scenario Outline: <the two versions>
      Given a modified-structural test
      And it is the only test that names the changed code
      And its cells are R00 PASS, R10 PASS, R01 <R01> and R11 PASS
      When the row is judged
      Then the test is reported as:
        | class   | changed code                    |
        | <class> | Sources/Ledger/Ledger.swift:1-5 |

      Examples:
        | the two versions | R01    | class               |
        | They agree       | PASS   | modified-structural |
        | They disagree    | FAIL@A | modified-assertive  |
