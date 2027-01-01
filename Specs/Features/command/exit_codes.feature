Feature: Exit codes

  A script can tell from the exit code whether there is a report (RP-8): 0 means that it was written, 2 that the
  command, git or the configuration was wrong, and 3 that part of the run couldn't be done. What the report found
  doesn't change the code, so 0 doesn't mean that the pull request is fine.

  Background:
    Given Sources/Ledger/Ledger.swift at base is:
      """swift
      public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
      """
    And Sources/Ledger/Ledger.swift at head is:
      """swift
      public func total(_ values: [Int]) -> Int { values.reduce(1, +) }
      """
    And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
      """swift
      import Testing
      import Ledger

      @Test func totals() {
          #expect(total([1, 2]) == 3)
      }
      """

  Rule: A run that could do all its work exits with 0, whatever its report says

    Scenario: A test that starts to fail still gives exit code 0
      Given the tests give:
        | test                 | R00  | R11    |
        | LedgerTests/totals() | PASS | FAIL@A |
      When the command is "td-review pr"
      Then it exits with 0
      And it prints the lines:
        """
        1 of 1 tests change outcome between old and new code (1 suspicious).
        """

    # The step says that the build fails. The code above is only an example, and would build.
    Scenario: New code that doesn't build still gives exit code 0
      Given the head revision does not build
      When the command is "td-review pr"
      Then it exits with 0
      And it mentions "Head build failed (R10, R11 build-failed): Sources/Ledger/Ledger.swift does not build"

  Rule: A command TD-Review can't carry out exits with 2, says why on standard error and prints no report

    Scenario Outline: <what>
      When the command is "td-review <command>"
      Then it exits with 2
      And it prints nothing but errors
      And its errors have the lines:
        """
        <error>
        """

      Examples:
        | what                 | command            | error                                          |
        | A tier there isn't   | pr --tier 5        | Error: --tier must be 0, 1 or 2                |
        | A commit there isn't | pr --base v9       | error: --base 'v9' does not name a commit      |
        | A file there isn't   | pr --config ci.yml | error: ci.yml (--config): cannot read the file |

    Scenario: An option there isn't is named, and the command exits with 2
      When the command is "td-review pr --fast"
      Then it exits with 2
      And it prints nothing but errors
      And it mentions "Unknown option '--fast'"

    # Reading a pull request from GitHub by its number is planned (IN-4).
    Scenario Outline: A pull request's <form> is answered with how to check it
      When the command is "td-review pr <typed>"
      Then it exits with 2
      And it prints nothing but errors
      And its errors have the lines:
        """
        Error: Unexpected argument '<typed>'. To check a GitHub pull request, check it out first (gh pr checkout 12), then run td-review pr
        """

      Examples:
        | form    | typed                                 |
        | number  | 12                                    |
        | address | https://github.com/owner/name/pull/12 |

    Scenario: A key .td-review.yml doesn't have
      Given .td-review.yml, the same at base and head, is:
        """yaml
        teir: 1
        """
      When the command is "td-review pr"
      Then it exits with 2
      And it prints nothing but errors
      And it mentions "unknown key `teir`"

  Rule: A script that should stop on a bad result reads the JSON report

    # `td-review pr --format json` gives each test the level of its finding.
    Scenario: A test that starts to fail is suspicious there
      Given the tests give:
        | test                 | R00  | R11    |
        | LedgerTests/totals() | PASS | FAIL@A |
      When the pull request is judged
      Then the JSON mentions '"level" : "suspicious"'

    # Again only the step says that the new code doesn't build. The report says so first. No test could be judged, so
    # none is suspicious, and a script that looks only for suspicious tests lets this pull request through. It has to
    # look for "head_broken" too, and for test files that TD-Review left out because they don't compile. The README says
    # neither. Should TD-Review have an option that fails instead (OQ-8), or show such a script?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/61
    @undecided
    Scenario: When the new code doesn't build, no test is suspicious
      Given the head revision does not build
      And the tests give:
        | test                 | R00  | R11         |
        | LedgerTests/totals() | PASS | DNC(target) |
      When the pull request is judged
      Then in the headline, "Head build failed" comes before "1 indeterminate"
      And the JSON mentions '"head_broken" : "Sources/Ledger/Ledger.swift does not build"'
      And the JSON does not mention "suspicious"
