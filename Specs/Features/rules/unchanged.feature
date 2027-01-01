Feature: A test the pull request did not edit

  TD-Review runs a test against the old code and the new code, and the rule table (§7.7) turns the results
  into a finding. An unchanged test has two cells: R00, the test at base on the code at base, and R11,
  the test at head on the code at head. A support-affected test has the same body at both, but something
  it may use changed, such as a helper in its test target (CL-2), so it has four: R10 is the old support
  on the new code, and R01 the new support on the old code.

  Rule: An unchanged test is judged by what it said before and what it says now

    Scenario Outline: R00 <R00>, R11 <R11>: <finding>
      Given an unchanged test
      And its cells are R00 <R00> and R11 <R11>
      When the row is judged
      Then the primary finding is <rule> at level <level>
      And it reads "<rule> <finding>"

      Examples: It passed
        | R00  | R11       | rule | level      | finding                                   |
        | PASS | PASS      | U1   | neutral    | Held                                      |
        | PASS | FAIL@A    | U2   | suspicious | Regression                                |
        | PASS | CRASH     | U2   | suspicious | Regression                                |
        | PASS | TIMEOUT   | U2   | suspicious | Regression                                |
        | PASS | SKIPPED   | U6   | suspicious | Newly skipped at runtime                  |
        | PASS | DNC(unit) | U8   | suspicious | Unchanged test no longer compiles at head |

      Examples: It failed
        | R00     | R11       | rule | level      | finding                                   |
        | FAIL@A  | PASS      | U3   | note       | Incidental fix                            |
        | FAIL@A  | FAIL@A    | U4   | neutral    | Pre-existing failure                      |
        | FAIL@A  | ERROR     | U5   | note       | Failure changed shape                     |
        | TIMEOUT | CRASH     | U5   | note       | Failure changed shape                     |
        | FAIL@A  | DNC(unit) | U8   | suspicious | Unchanged test no longer compiles at head |

      Examples: It was skipped
        | R00     | R11     | rule | level   | finding            |
        | SKIPPED | SKIPPED | U9   | neutral | Skipped both sides |

    # U4 and U5 compare the kind of failure (FAIL, ERROR, CRASH or TIMEOUT), not where it happened.
    Scenario: A failure that moved from an assertion to the setup is still the same kind
      Given an unchanged test
      And its cells are R00 FAIL@A and R11 FAIL(setup)
      When the row is judged
      Then the primary finding is U4 at level neutral

  Rule: A known issue that does not happen at head is a pass, and is noted

    XFAIL is a test whose known issue happened, and XPASS one whose known issue did not.

    Scenario: The issue happened at base and not at head
      Given an unchanged test
      And its cells are R00 XFAIL and R11 XPASS
      When the row is judged
      Then the primary finding is U7 at level note
      And it reads "U7 Known issue no longer reproduces"
      And the recorded findings are:
        | rule | level         | note                                          |
        | U7   | note          | the test fails now: remove its withKnownIssue |
        | gate | indeterminate |                                               |

    # The test passed on both sides, but its known issue is no pass of the usual kind, so it isn't counted as held.
    Scenario: The issue happened at both revisions
      Given an unchanged test
      And its cells are R00 XFAIL and R11 XFAIL
      When the row is judged
      Then the primary finding is U10 at level neutral
      And it reads "U10 Known issue on both sides"

    # Nothing changed here, so it is an open question whether U7 should say anything (the questions for the PRD
    # after E50). U7's pattern is XPASS at head, whatever happened at base (§7.7).
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario: The issue happened at neither revision
      Given an unchanged test
      And its cells are R00 XPASS and R11 XPASS
      When the row is judged
      Then the primary finding is U7 at level note
      And the recorded findings are:
        | rule | level   |
        | U7   | note    |
        | U1   | neutral |

  Rule: A pass under XCTest may be a skip

    # SwiftPM's XCTest results don't tell a skipped test from one that passed (E9, E40).
    Scenario: A held XCTest test says so
      Given an unchanged test
      And it is an XCTest test
      And its cells are R00 PASS and R11 PASS
      When the row is judged
      Then the recorded findings are:
        | rule | level   | note                       |
        | U1   | neutral | passed-or-skipped (xctest) |

  Rule: A result that settles nothing is Indeterminate, and the report names the cell

    Scenario Outline: R00 <R00>, R11 <R11>
      Given an unchanged test
      And its cells are R00 <R00> and R11 <R11>
      When the row is judged
      Then the primary finding is <rule> at level indeterminate
      And it reads "Indeterminate: <reason>"

      Examples:
        | R00        | R11             | rule | reason              |
        | PASS       | FLAKY(2/3)      | gate | R11 FLAKY(2/3)      |
        | FLAKY(2/3) | PASS            | gate | R00 FLAKY(2/3)      |
        | PASS       | DNC(collateral) | gate | R11 DNC(collateral) |
        | PASS       | XFAIL           | gate | R11 XFAIL           |
        | SKIPPED    | PASS            | gate | R00 SKIPPED         |
        | PASS       | INFRA           | H1   | R11 INFRA           |

  Rule: On a support-affected test the same rules judge the new code against the old support

    They read R00 and R10, so the support edit can't hide what the code change did. U8 and U9 read R11 too: a test that
    compiles at head is never said not to (E144), and one that runs there is never said to be skipped (E147).

    Scenario Outline: R00 <R00>, R10 <R10>, the same with the new support
      Given a support-affected test
      And its cells are R00 <R00>, R10 <R10>, R01 <R00> and R11 <R10>
      When the row is judged
      Then the primary finding is <rule> at level <level>

      Examples:
        | R00     | R10       | rule | level      |
        | PASS    | PASS      | U1   | neutral    |
        | PASS    | FAIL@A    | U2   | suspicious |
        | FAIL@A  | PASS      | U3   | note       |
        | FAIL@A  | FAIL@A    | U4   | neutral    |
        | FAIL@A  | ERROR     | U5   | note       |
        | PASS    | SKIPPED   | U6   | suspicious |
        | PASS    | DNC(unit) | U8   | suspicious |
        | SKIPPED | SKIPPED   | U9   | neutral    |

    Scenario Outline: A test that is switched on again and reads <R11> on the new code is not "skipped both sides"
      Given a support-affected test
      And its cells are R00 SKIPPED, R10 SKIPPED, R01 PASS and R11 <R11>
      When the row is judged
      Then the primary finding is gate at level indeterminate

      Examples:
        | R11    |
        | PASS   |
        | FAIL@A |

  Rule: When the new support changes the result on the new code, or fails only on the old, an S rule says how

    Scenario Outline: <finding>: R00 <R00>, R10 <R10>, R01 <R01>, R11 <R11>
      Given a support-affected test
      And its cells are R00 <R00>, R10 <R10>, R01 <R01> and R11 <R11>
      When the row is judged
      Then the primary finding is <rule> at level <level>
      And it reads "<rule> <finding>"

      Examples:
        | R00    | R10    | R01    | R11    | rule | level           | finding                                 |
        | FAIL@A | FAIL@A | PASS   | PASS   | S1   | suspicious      | Green by fixture                        |
        | PASS   | PASS   | PASS   | FAIL@A | S2   | note            | Support-dependent outcome               |
        | FAIL@A | FAIL@A | FAIL@A | PASS   | S2   | note            | Support-dependent outcome               |
        | PASS   | FAIL@A | PASS   | PASS   | S3   | most-suspicious | Regression masked by a support change   |
        | PASS   | FAIL@A | FAIL@A | PASS   | S5   | verify          | Expected value changed outside the test |
        | PASS   | PASS   | FAIL@A | PASS   | S4   | note            | Support discriminates                   |

    # Here the old support doesn't compile with the new code, so the code change has no result of its own. Whether the
    # test is broken, red or fine at head is read from R11 (E144).
    Scenario Outline: R10 DNC(unit), R00 <R00>, R11 <R11>
      Given a support-affected test
      And its cells are R00 <R00>, R10 DNC(unit), R01 DNC(unit) and R11 <R11>
      When the row is judged
      Then the primary finding is <rule> at level <level>
      And it reads "<finding>"

      Examples:
        | R00    | R11       | rule | level         | finding                                               |
        | PASS   | DNC(unit) | U8   | suspicious    | U8 Unchanged test no longer compiles at head          |
        | PASS   | FAIL@A    | S6   | suspicious    | S6 Red at head; its old version doesn't compile there |
        | PASS   | PASS      | gate | indeterminate | Indeterminate: R01 DNC(unit) · R10 DNC(unit)          |
        | FAIL@A | FAIL@A    | gate | indeterminate | Indeterminate: R10 DNC(unit)                          |

    # S5 is milder than S3, so it needs a plain failure on the old code. A new helper that calls the pull request's own
    # new function doesn't compile there, and so nothing shows that it still tells the old code from the new.
    Scenario Outline: R01 <R01> leaves S3 as it is
      Given a support-affected test
      And its cells are R00 PASS, R10 FAIL@A, R01 <R01> and R11 PASS
      When the row is judged
      Then the primary finding is S3 at level most-suspicious

      Examples:
        | R01        |
        | DNC(unit)  |
        | FLAKY(2/3) |
        | SKIPPED    |

    Scenario: S5 is not read on a test whose inputs are random, and S3 stays
      Given a support-affected test
      And its inputs are random
      And its cells are R00 PASS, R10 FAIL@A, R01 FAIL@A and R11 PASS
      When the row is judged
      Then the primary finding is S3 at level most-suspicious

    # Another run could draw other inputs, so one failure with the new support proves nothing (E40).
    Scenario: S4 is not read on a test whose inputs are random
      Given a support-affected test
      And its inputs are random
      And its cells are R00 PASS, R10 PASS, R01 FAIL@A and R11 PASS
      When the row is judged
      Then the primary finding is U1 at level neutral

    Scenario: Without R10 there is nothing to say
      Given a support-affected test
      And the run is at tier 1
      And its cells are R00 PASS, R01 PASS and R11 PASS
      When the row is judged
      Then the primary finding is gate at level indeterminate
      And it reads "Indeterminate: R10 not run (tier 1)"
