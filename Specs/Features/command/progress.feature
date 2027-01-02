Feature: What a run says while you wait

  A run takes from half a minute to several minutes, most of it in Swift's build tool. So TD-Review says on standard
  error when a step begins, with the seconds since the start, and you can tell slow from stuck (E156). The lines aren't
  part of the report, which is on standard output and the same for the same commits (NFR-1). The times are left out here.

  Background:
    Given Sources/Ledger/Ledger.swift at base is:
      """swift
      public func total(_ values: [Int]) -> Int { values.reduce(1, +) }
      """
    And Sources/Ledger/Ledger.swift at head is:
      """swift
      public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
      """
    And Tests/LedgerTests/LedgerTests.swift at base is:
      """swift
      import Testing
      import Ledger

      @Test func totals() {
          #expect(total([1, 2]) == 4)
      }

      @Test func nothing() {
          #expect(total([]) == 1)
      }
      """
    And Tests/LedgerTests/LedgerTests.swift at head is:
      """swift
      import Testing
      import Ledger

      @Test func totals() {
          #expect(total([1, 2]) == 3)
      }

      @Test func nothing() {
          #expect(total([]) == 0)
      }
      """
    And the tests give:
      | test                  | R00  | R01    | R10    | R11  |
      | LedgerTests/totals()  | PASS | FAIL@A | FAIL@A | PASS |
      | LedgerTests/nothing() | PASS | FAIL@A | FAIL@A | PASS |

  Scenario: Each step is named when it begins
    When the command is "td-review pr"
    Then it exits with 0
    And it says step by step:
      """
      comparing the tests of the two commits
      old code: building
      old code: running tests
      new code: building
      new code: running tests
      new tests on the old code: building
      new tests on the old code: running tests
      new code: running some tests again, to compare
      old tests on the new code: building
      old tests on the new code: running tests
      old code: building again
      old code: running some tests again, to compare
      old code: repeating 2 tests, to confirm a changed result
      new tests on the old code: building again
      new tests on the old code: repeating 2 tests, to confirm a changed result
      old tests on the new code: repeating 2 tests, to confirm a changed result
      new code: building again
      new code: repeating 2 tests, to confirm a changed result
      writing the report
      """

  Scenario: At tier 0 there are only two builds
    When the command is "td-review pr --tier 0"
    Then it says step by step:
      """
      comparing the tests of the two commits
      old code: building
      old code: running tests
      new code: building
      new code: running tests
      writing the report
      """

  # For a script that shows what is on standard error only when something went wrong, say.
  Scenario: With --quiet it names no step, and still warns
    When the command is "td-review pr --tier 0 --quiet"
    Then it exits with 0
    And it does not mention "old code: building"
    And it mentions "warning: td-review pr builds and runs the code of both commits"

  Scenario: After Control-C it says that there is no report, and nothing else
    When the command "td-review pr" is sent SIGINT while it tests
    Then it exits with 130
    And it says step by step:
      """
      comparing the tests of the two commits
      old code: building
      old code: running tests
      """
    And its errors have the lines:
      """
      stopped before it was finished, so there is no report
      """

  Scenario Outline: It says so too <when>
    When the command "<command>" is sent SIGINT while it <step>
    Then it exits with 130
    And its errors have the lines:
      """
      stopped before it was finished, so there is no report
      """
    And its folder in the temporary directory is gone

    Examples:
      | when                         | command              | step     |
      | before the first build       | td-review pr         | compares |
      | with --quiet                 | td-review pr --quiet | tests    |

  # `head` ends after the first line. The next one would otherwise end the run too, with no report, and its files would
  # stay.
  Scenario: A run goes on when nobody reads its lines any more
    When the command is "td-review pr --tier 0 2>&1 >$TMPDIR/report | head -n 1; cat $TMPDIR/report"
    Then it prints the lines:
      """
      0 of 2 tests change outcome between old and new code.
      """
    And its folder in the temporary directory is gone

  Scenario: A run goes on when its standard error is closed
    When the command is "td-review pr --tier 0 2>&-"
    Then it exits with 0
    And it prints the lines:
      """
      0 of 2 tests change outcome between old and new code.
      """
