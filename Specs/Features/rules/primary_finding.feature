Feature: Which finding a row is listed under

  A row can match several rules. revid records every match, and lists the row under one, its primary
  finding (FI-1). In order of severity the levels are most-suspicious, suspicious, verify, note,
  indeterminate, uninformative, expected and neutral (§6.7). The recorded findings below are in that order
  too, and at the same level by rule ID.

  Rule: The most severe level wins

    Scenario: A regression that a support change hides
      Given a support-affected test
      And its cells are R00 PASS, R10 FAIL@A, R01 PASS and R11 PASS
      When the row is judged
      Then the primary finding is S3 at level most-suspicious
      And the recorded findings are:
        | rule | level           |
        | S3   | most-suspicious |
        | U2   | suspicious      |

    Scenario: A failure that a support change turned green
      Given a support-affected test
      And its cells are R00 FAIL@A, R10 FAIL@A, R01 PASS and R11 PASS
      When the row is judged
      Then the primary finding is S1 at level suspicious
      And the recorded findings are:
        | rule | level      |
        | S1   | suspicious |
        | U4   | neutral    |

    Scenario: A changed behaviour whose known issue is gone
      Given a modified-structural test
      And its cells are R00 PASS, R10 FAIL@A, R01 FAIL@A and R11 XPASS
      When the row is judged
      Then the primary finding is M3 at level verify
      And the recorded findings are:
        | rule | level  |
        | M3   | verify |
        | U7   | note   |

    Scenario: An edit the new API forced, on a test whose known issue is gone
      Given a modified-structural test
      And its cells are R00 PASS, R10 DNC(unit), R01 PASS and R11 XPASS
      When the row is judged
      Then the primary finding is U7 at level note
      And the recorded findings are:
        | rule | level         |
        | U7   | note          |
        | M8   | indeterminate |

    # No row can match any of these pairs, so the choice between each two neighbouring levels is shown on its own.
    Scenario Outline: A finding at level <level> wins over one at <lower>
      When a row matches both <second> and <first>
      Then the primary finding is <first> at level <level>

      Examples:
        | first | level           | second | lower         |
        | X1    | most-suspicious | M2     | suspicious    |
        | M9    | suspicious      | M3     | verify        |
        | M10   | verify          | M7     | note          |
        | U3    | note            | M8     | indeterminate |
        | M8    | indeterminate   | N2     | uninformative |
        | N2    | uninformative   | N1     | expected      |
        | N1    | expected        | M1     | neutral       |

  Rule: At the same level, the lowest rule ID wins

    Scenario: S2 and U5 are both notes
      Given a support-affected test
      And its cells are R00 FAIL@A, R10 ERROR, R01 FAIL@A and R11 PASS
      When the row is judged
      Then the primary finding is S2 at level note
      And the recorded findings are:
        | rule | level |
        | S2   | note  |
        | U5   | note  |

    Scenario: U3 and U7 are both notes
      Given an unchanged test
      And its cells are R00 FAIL@A and R11 XPASS
      When the row is judged
      Then the primary finding is U3 at level note
      And the recorded findings are:
        | rule | level |
        | U3   | note  |
        | U7   | note  |

    # IDs are compared by letter, then number, then suffix, so M3 comes before M10. No row can match any of
    # these pairs, so the choice is shown on its own.
    Scenario Outline: <first> comes before <second>
      When a row matches both <second> and <first>
      Then the primary finding is <first> at level <level>

      Examples:
        | first | second | level      |
        | M3    | M10    | verify     |
        | M2    | M9     | suspicious |
        | N1i   | N3     | note       |

  Rule: A cell that settles nothing stops the rules that need it

    The stopped rules leave one finding, `gate`, which names the cell.

    Scenario: A stopped rule that could be more severe makes the row Indeterminate
      Given a support-affected test
      And its cells are R00 PASS, R10 PASS, R01 FLAKY(2/3) and R11 PASS
      When the row is judged
      Then the primary finding is gate at level indeterminate
      And it reads "Indeterminate: R01 FLAKY(2/3)"
      And the recorded findings are:
        | rule | level         |
        | gate | indeterminate |
        | U1   | neutral       |

    # Here S4 is stopped. It is a note too, and U7 already is one.
    Scenario: A stopped rule that could only be as severe changes nothing
      Given a support-affected test
      And its cells are R00 PASS, R10 XPASS, R01 FLAKY(2/3) and R11 PASS
      When the row is judged
      Then the primary finding is U7 at level note
      And the recorded findings are:
        | rule | level         |
        | U7   | note          |
        | gate | indeterminate |
        | U1   | neutral       |

    # Here M8 is stopped: it needs to know whether the old version ran on the old code. It is less severe than
    # M9, so M9 stands.
    Scenario: A stopped rule that could only be less severe changes nothing
      Given a modified-structural test
      And its cells are R00 FLAKY(2/3), R10 DNC(unit), R01 PASS and R11 FAIL@A
      When the row is judged
      Then the primary finding is M9 at level suspicious
      And the recorded findings are:
        | rule | level         |
        | M9   | suspicious    |
        | gate | indeterminate |

    # S1, S4 and one form of S2 read R01. All three need R11 to pass, so its failure already rules them out. The
    # other form of S2, which matches here, doesn't read R01.
    Scenario: A rule that another cell already rules out is not stopped
      Given a support-affected test
      And its cells are R00 PASS, R10 PASS, R01 FLAKY(2/3) and R11 FAIL@A
      When the row is judged
      Then the primary finding is S2 at level note
      And the recorded findings are:
        | rule | level   |
        | S2   | note    |
        | U1   | neutral |

  Rule: When a build fails or cannot be made, the row says which

    Scenario: The base does not build, so nothing is compared with it
      Given an unchanged test
      And the base revision does not build
      And its cells are R00 DNC(target) and R11 FAIL@A
      When the row is judged
      Then the primary finding is B1 at level indeterminate
      And it reads "Indeterminate: the base does not build"

    Scenario: A red new test needs no base
      Given a new test
      And the base revision does not build
      And its cells are R01 DNC(target) and R11 FAIL@A
      When the row is judged
      Then the primary finding is N4 at level suspicious
      And the recorded findings are:
        | rule | level         |
        | N4   | suspicious    |
        | B1   | indeterminate |

    Scenario: A cell that could not be built comes before one that settles nothing
      Given a modified-structural test
      And its cells are R00 PASS, R10 HARNESS-INCOMPATIBLE(overlay), R01 FLAKY(2/3) and R11 PASS
      When the row is judged
      Then the primary finding is H1 at level indeterminate
      And it reads "Indeterminate: R10 HARNESS-INCOMPATIBLE(overlay)"
      And the recorded findings are:
        | rule | level         |
        | H1   | indeterminate |
        | gate | indeterminate |

    Scenario: A head that does not build comes before a cell that could not be built
      Given a new test
      And the head revision does not build
      And its cells are R01 HARNESS-INCOMPATIBLE(overlay) and R11 DNC(target)
      When the row is judged
      Then the primary finding is gate at level indeterminate
      And it reads "Indeterminate: R11 DNC(target)"
