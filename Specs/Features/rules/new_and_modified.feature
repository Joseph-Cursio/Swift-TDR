Feature: A test the pull request added or edited

  A new test has no old version, so it has two cells: R01, the test on the old code, and R11, the test on
  the new code. An edited test has four, and they are given here as two pairs: R00 and R10 are its old
  version on the old and the new code, R01 and R11 its new version on the old and the new code.

  Rule: A new test is evidence for the change when it fails without it

    Scenario Outline: R01 <R01>, R11 <R11>: <finding>
      Given a new test
      And its cells are R01 <R01> and R11 <R11>
      When the row is judged
      Then the primary finding is <rule> at level <level>
      And it reads "<rule> <finding>"

      Examples: It passes at head
        | R01         | R11  | rule | level         | finding                                    |
        | FAIL@A      | PASS | N1   | expected      | Demonstrates change                        |
        | FAIL(setup) | PASS | N1i  | note          | Fails on old code for an incidental reason |
        | ERROR       | PASS | N1i  | note          | Fails on old code for an incidental reason |
        | DNC(unit)   | PASS | N2   | uninformative | New API covered                            |
        | PASS        | PASS | N3   | note          | Does not discriminate                      |

      Examples: It fails at head, whatever it did on the old code
        | R01                           | R11    | rule | level      | finding      |
        | PASS                          | FAIL@A | N4   | suspicious | Red new test |
        | FAIL@A                        | CRASH  | N4   | suspicious | Red new test |
        | DNC(unit)                     | FAIL@A | N4   | suspicious | Red new test |
        | FLAKY(2/3)                    | FAIL@A | N4   | suspicious | Red new test |
        | HARNESS-INCOMPATIBLE(overlay) | FAIL@A | N4   | suspicious | Red new test |

      Examples: It checks nothing at head
        | R01  | R11     | rule | level      | finding       |
        | PASS | SKIPPED | N5   | suspicious | Born silenced |

      # A known issue that happens reads as a pass, and somebody should look at it. See rules/known_issues.
      Examples: It has a known issue at head
        | R01         | R11   | rule | level      | finding                                 |
        | FAIL@A      | XFAIL | N6   | verify     | Demonstrates change, with a known issue |
        | XFAIL       | XFAIL | N3   | note       | Does not discriminate                   |
        | PASS        | XFAIL | N7   | suspicious | Known issue on the new code only        |
        | XPASS       | XFAIL | N7   | suspicious | Known issue on the new code only        |
        | FAIL(setup) | XFAIL | N7   | suspicious | Known issue on the new code only        |
        | DNC(unit)   | XFAIL | N7   | suspicious | Known issue on the new code only        |

  Rule: A new test that passes without the change is suspicious when nothing else demonstrates the code it names

    Scenario: No other test demonstrates it
      Given a new test
      And it is the only test that names the changed code
      And its cells are R01 PASS and R11 PASS
      When the row is judged
      Then the primary finding is N3 at level suspicious

    Scenario: Another test demonstrates it
      Given a new test
      And another new test that names the same changed code fails without the change
      And its cells are R01 PASS and R11 PASS
      When the row is judged
      Then the primary finding is N3 at level note

  Rule: Without the old code to compare with, a new test is judged only by what the new code alone shows

    Scenario Outline: At tier 0, R11 <R11>
      Given a new test
      And the run is at tier 0
      And its only cell is R11 <R11>
      When the row is judged
      Then the primary finding is <rule> at level <level>
      And it reads "<text>"

      Examples:
        | R11     | rule | level         | text                                |
        | PASS    | gate | indeterminate | Indeterminate: R01 not run (tier 0) |
        | XPASS   | U7   | note          | U7 Known issue no longer reproduces |
        | FAIL@A  | N4   | suspicious    | N4 Red new test                     |
        | SKIPPED | N5   | suspicious    | N5 Born silenced                    |

  Rule: When both versions of an edited test pass on both codes, the edit itself decides

    Scenario Outline: A <class> test that always passes
      Given a <class> test
      And its cells are R00 PASS, R10 PASS, R01 PASS and R11 PASS
      When the row is judged
      Then the primary finding is <rule> at level <level>
      And it reads "<rule> <finding>"

      Examples:
        | class               | rule | level      | finding                   |
        | modified-structural | M1   | neutral    | Test refactor             |
        | modified-input      | M2   | suspicious | Possibly weakened (input) |

    Scenario Outline: A test whose assertions changed (<direction>) and that always passes
      Given a modified-assertive test
      And the edit to its assertions is <direction>
      And its cells are R00 PASS, R10 PASS, R01 PASS and R11 PASS
      When the row is judged
      Then the primary finding is <rule> at level <level>
      And it reads "<rule> <finding>"

      Examples:
        | direction | rule | level      | finding                     |
        | looser    | M2   | suspicious | Possibly weakened (looser)  |
        | changed   | M2   | suspicious | Possibly weakened (changed) |
        | unknown   | M2   | suspicious | Possibly weakened (unknown) |
        | stricter  | M2s  | neutral    | Tightened, not exercised    |

  Rule: Otherwise the two versions' results decide, whatever the edit was

    Scenario Outline: <finding>: old version <R00> then <R10>, new version <R01> then <R11>
      Given a modified-assertive test
      And the edit to its assertions is changed
      And its cells are R00 <R00>, R10 <R10>, R01 <R01> and R11 <R11>
      When the row is judged
      Then the primary finding is <rule> at level <level>
      And it reads "<rule> <finding>"

      Examples: The old version passed on the old code
        | R00  | R10       | R01       | R11  | rule | level         | finding                                             |
        | PASS | FAIL@A    | FAIL@A    | PASS | M3   | verify        | Intended behaviour change                           |
        | PASS | FAIL@A    | PASS      | PASS | M4   | suspicious    | Loosened to pass                                    |
        | PASS | PASS      | FAIL@A    | PASS | M5   | expected      | Strengthened                                        |
        | PASS | DNC(unit) | PASS      | PASS | M8   | indeterminate | API-forced edit                                     |
        | PASS | FAIL@A    | DNC(unit) | PASS | M10  | verify        | Behaviour change; new spec unverifiable on old code |
        | PASS | PASS      | DNC(unit) | PASS | M11  | uninformative | Extended to new API                                 |

      Examples: The old version was already failing
        | R00    | R10       | R01       | R11  | rule | level         | finding                      |
        | FAIL@A | FAIL@A    | PASS      | PASS | M6   | suspicious    | Repaired by editing the test |
        | FAIL@A | FAIL@A    | FAIL@A    | PASS | M6   | suspicious    | Repaired by editing the test |
        | FAIL@A | FAIL@A    | DNC(unit) | PASS | M6   | suspicious    | Repaired by editing the test |
        | FAIL@A | PASS      | PASS      | PASS | M7   | note          | Fixed, test also touched     |
        | FAIL@A | PASS      | DNC(unit) | PASS | M7   | note          | Fixed, test also touched     |
        | FAIL@A | DNC(unit) | DNC(unit) | PASS | M8   | indeterminate | API-forced edit              |

      Examples: The new version fails at head
        | R00    | R10    | R01    | R11    | rule | level      | finding                   |
        | PASS   | PASS   | PASS   | FAIL@A | M9   | suspicious | Modified test red at head |
        | PASS   | FAIL@A | FAIL@A | FAIL@A | M9   | suspicious | Modified test red at head |
        | FAIL@A | FAIL@A | FAIL@A | ERROR  | M9   | suspicious | Modified test red at head |

    # M6 and M7 accept a new version that passed, failed or itself did not compile on the old code (FI-3). One left
    # out of the build because a neighbour in its file doesn't compile did none of these.
    Scenario: A new version left out of the build of the old code settles nothing
      Given a modified-assertive test
      And the edit to its assertions is changed
      And its cells are R00 FAIL@A, R10 FAIL@A, R01 DNC(collateral) and R11 PASS
      When the row is judged
      Then the primary finding is gate at level indeterminate
      And it reads "Indeterminate: R01 DNC(collateral)"

    Scenario Outline: Below tier 2 an edited test is judged only when it fails at head: R11 <R11>
      Given a modified-structural test
      And the run is at tier 1
      And its cells are R00 PASS, R01 PASS and R11 <R11>
      When the row is judged
      Then the primary finding is <rule> at level <level>

      Examples: It fails
        | R11    | rule | level      |
        | FAIL@A | M9   | suspicious |

      # §6.6 says tier 1 shows whether an edited test discriminates, but every M rule except M9 reads R10, which only
      # tier 2 runs. It is an open question for the PRD (after E50).
      # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
      @undecided
      Examples: It passes
        | R11  | rule | level         |
        | PASS | gate | indeterminate |
