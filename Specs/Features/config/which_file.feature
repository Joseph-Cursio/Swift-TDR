Feature: Which .td-review.yml is read

  A pull request can edit any file, and `.td-review.yml` says which tests are known flaky and how much is run. So TD-Review
  reads the base commit's copy (E57), here 3f1c2ab: the last commit of main that the pull request's branch has,
  unless `--base` names another (IN-1). An edit to the file takes effect once it is merged. `--config` names a file to
  read instead.

  Rule: The base commit's file is read, whatever the pull request does to it

    Scenario: The pull request changes it
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      And the .td-review.yml at head:
        """yaml
        tier: 0
        repeat: 1
        """
      When the configuration is read
      Then the configuration comes from ".td-review.yml at base 3f1c2ab"
      And the setting tier is "1", from ".td-review.yml at base 3f1c2ab"
      And the setting repeat is "3", from "profile default"
      And TD-Review warns "the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is merged, or now with --config"

    Scenario: The pull request adds it
      Given no .td-review.yml
      And the .td-review.yml at head:
        """yaml
        tier: 0
        """
      When the configuration is read
      Then the configuration comes from "no .td-review.yml at base 3f1c2ab"
      And the setting tier is "2", from "profile default"
      And TD-Review warns "the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is merged, or now with --config"

    Scenario: The pull request deletes it
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      And no .td-review.yml at head
      When the configuration is read
      Then the setting tier is "1", from ".td-review.yml at base 3f1c2ab"
      And TD-Review warns "the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is merged, or now with --config"

    Scenario: The pull request leaves it alone
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      When the configuration is read
      Then the setting tier is "1", from ".td-review.yml at base 3f1c2ab"
      And TD-Review gives no warning

    # This is what the rule is for: the test would otherwise read as a known-flaky note (CF-2).
    Scenario: The pull request lists the test it breaks as known flaky
      Given no .td-review.yml
      And the .td-review.yml at head:
        """yaml
        known_flaky:
          - LedgerTests/add()
        """
      And the pull request changes Sources/Ledger/Ledger.swift
      And the modules each test target uses are:
        | test target | modules |
        | LedgerTests | Ledger  |
      And the tests are:
        | test              | class     | R00  | R11    |
        | LedgerTests/add() | unchanged | PASS | FAIL@A |
      When the run is judged
      Then the tests' findings are:
        | test              | finding       | level      |
        | LedgerTests/add() | U2 Regression | suspicious |
      And TD-Review gives the warnings:
        """
        the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is merged, or now with --config
        the PR puts 1 test on the known-flaky list, so once it is merged a regression there is only a note (CF-2): LedgerTests/add()
        """

  Rule: No other copy is read in its place

    # The pull request gets main's copy once main is merged into its branch.
    Scenario: Main changed it after the pull request branched off
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      And main has since changed the .td-review.yml to:
        """yaml
        tier: 0
        """
      When the configuration is read
      Then the setting tier is "1", from ".td-review.yml at base 3f1c2ab"
      And TD-Review gives no warning

    # 9d04e6b is main's last commit. The pull request didn't change the file, and TD-Review says it did: it compares the
    # file at base with the file at head. Should it warn only of the pull request's own change?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/54
    @undecided
    Scenario: Main changed it, and --base names main
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      And main has since changed the .td-review.yml to:
        """yaml
        tier: 0
        """
      And the command line has --base main
      When the configuration is read
      Then the setting tier is "0", from ".td-review.yml at base 9d04e6b"
      And TD-Review warns "the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is merged, or now with --config"

    # Main took add() off its list and put total() on it. The pull request's older copy is as it was, and merging it
    # changes neither, so no warning says that the pull request does (E128).
    Scenario: Main changed the known-flaky list, and --base names main
      Given the .td-review.yml:
        """yaml
        known_flaky:
          - LedgerTests/add()
        """
      And main has since changed the .td-review.yml to:
        """yaml
        known_flaky:
          - LedgerTests/total()
        """
      And the command line has --base main
      When the configuration is read
      Then the setting known_flaky is "LedgerTests/total()", from ".td-review.yml at base 9d04e6b"
      And TD-Review warns "the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is merged, or now with --config"

    # TD-Review reads commits, never the checkout (NFR-4). This is `td-review config`, or a run given `--head`: without it,
    # `td-review pr` and `td-review classify` stop when a committed file has an edit that isn't committed (IN-3, D17).
    Scenario: The checkout has an edit that isn't committed
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      And an uncommitted .td-review.yml:
        """yaml
        tier: 0
        """
      When the configuration is read
      Then the setting tier is "1", from ".td-review.yml at base 3f1c2ab"
      And TD-Review gives no warning

    Scenario: The package is below the repository root
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      And the package is in Packages/Ledger, and the repository root has its own .td-review.yml:
        """yaml
        tier: 0
        """
      When the configuration is read
      Then the setting tier is "1", from "Packages/Ledger/.td-review.yml at base 3f1c2ab"

    Scenario: The package is below the repository root, and only the root has the file
      Given no .td-review.yml
      And the package is in Packages/Ledger, and the repository root has its own .td-review.yml:
        """yaml
        tier: 0
        """
      When the configuration is read
      Then the configuration comes from "no Packages/Ledger/.td-review.yml at base 3f1c2ab"
      And the setting tier is "2", from "profile default"

  Rule: A mistake in the base commit's file stops TD-Review, and one in the pull request's doesn't

    Scenario: The pull request corrects a mistake
      Given the .td-review.yml:
        """yaml
        tier: 9
        """
      And the .td-review.yml at head:
        """yaml
        tier: 1
        """
      When the configuration is read
      Then TD-Review stops with ".td-review.yml at base 3f1c2ab, line 1: `tier` must be a whole number from 0 to 2"

    # Once this is merged, TD-Review refuses the file on every later pull request. So it says so while the mistake can
    # still be corrected (E128).
    Scenario: The pull request makes a mistake
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      And the .td-review.yml at head:
        """yaml
        tier: 9
        """
      When the configuration is read
      Then the setting tier is "1", from ".td-review.yml at base 3f1c2ab"
      And TD-Review gives the warnings:
        """
        the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is merged, or now with --config
        TD-Review can't use the PR's .td-review.yml, so it can't say which tests the PR lists as known flaky, and once it is merged as it is, TD-Review stops at this file: .td-review.yml at head, line 1: `tier` must be a whole number from 0 to 2
        """

  Rule: --config names a file to read instead

    The file's path is relative to the directory TD-Review is run in, here the package's.

    # The file replaces the base commit's, so what it leaves out is the default's, not the base commit's.
    Scenario: A file that is in no commit
      Given the .td-review.yml:
        """yaml
        tier: 1
        repeat: 5
        """
      And an uncommitted ci.yml:
        """yaml
        tier: 0
        """
      And the command line has --config ci.yml
      When the configuration is read
      Then the configuration comes from "ci.yml (--config)"
      And the setting tier is "0", from "--config"
      And the setting repeat is "3", from "profile default"

    Scenario: The rest of the command line still wins over the file
      Given no .td-review.yml
      And an uncommitted ci.yml:
        """yaml
        tier: 0
        repeat: 5
        """
      And the command line has --config ci.yml
      And the command line has --tier 1
      When the configuration is read
      Then the setting tier is "1", from "command line (--tier)"
      And the setting repeat is "5", from "--config"

    # The way to try an edit to the file before it is merged, or to run at all when the base commit's has a mistake.
    # TD-Review was told which file to read, so it doesn't warn.
    Scenario: The pull request's own copy, in its checkout
      Given the .td-review.yml:
        """yaml
        tier: 9
        """
      And the .td-review.yml at head:
        """yaml
        tier: 1
        """
      And the command line has --config .td-review.yml
      When the configuration is read
      Then the configuration comes from ".td-review.yml (--config)"
      And the setting tier is "1", from "--config"
      And TD-Review gives no warning

    Scenario: A mistake in the file
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      And an uncommitted ci.yml:
        """yaml
        tier: 9
        """
      And the command line has --config ci.yml
      When the configuration is read
      Then TD-Review stops with "ci.yml (--config), line 1: `tier` must be a whole number from 0 to 2"

    # TD-Review doesn't fall back on the base commit's.
    Scenario: There is no such file
      Given the .td-review.yml:
        """yaml
        tier: 1
        """
      And the command line has --config ci.yml
      When the configuration is read
      Then TD-Review stops with "ci.yml (--config): cannot read the file"
