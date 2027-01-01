Feature: Which two commits are compared

  Without `--base`, TD-Review compares the last commit of the branch you are on with the commit where the branch left the
  default branch (IN-1). So what other people changed on main since then doesn't count as yours. The first lines of
  `td-review classify`, and the provenance of `td-review pr`, say which two commits were compared and why. With `--base`, it
  compares with exactly the commit you name. A warning says when that shows other people's changes as the branch's, and
  names a better base. It knows a main that is out of date by a newer one, such as upstream's (E134).

  Background:
    Given Sources/Ledger/Ledger.swift at base is:
      """swift
      public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
      """
    And Sources/Ledger/Ledger.swift at head is:
      """swift
      public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
      """
    And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
      """swift
      import Testing
      import Ledger

      @Test func totals() { #expect(total([1, 2]) == 3) }
      """

  Rule: Only what the branch changed counts, also when main has moved on

    Scenario: A colleague changed another file on main
      Given Sources/Ledger/Rates.swift on main is now:
        """swift
        public let euro = 1.08
        """
      When the command is "td-review classify"
      Then it exits with 0
      And it prints the lines:
        """
        base: 3f1c2ab (merge-base of HEAD and main)
        head: 7a44e10 (HEAD)
        """
      And it prints the lines:
        """
        Changed paths (1):
          production  modified  Sources/Ledger/Ledger.swift
        """

  Rule: If the base isn't where the branch left the project's main, a warning says that other people's changes are shown

    # `--base main` means main's last commit, so the colleague's new file reads as one this branch removes. `git diff
    # main...` and GitHub compare with the commit where the branch left main.
    Scenario: With --base main, a colleague's new file reads as one the branch deletes, and a warning says why
      Given Sources/Ledger/Rates.swift on main is now:
        """swift
        public let euro = 1.08
        """
      When the command is "td-review classify --base main"
      Then it exits with 0
      And it prints the lines:
        """
        warning: `main` has 1 commit that `HEAD` doesn't have, and what changed there is shown here as if this branch had undone it. Leave out `--base` to compare with the commit where this branch left `main`
        """
      And it prints the lines:
        """
        Changed paths (2):
          production  modified  Sources/Ledger/Ledger.swift
          production  deleted   Sources/Ledger/Rates.swift
        """

    # The colleague's commit fixes a bug and adds a test for it. The branch has neither, so the test reads as one that
    # this branch deleted to hide the bug: the harshest finding, for a change of one other line. So the report opens
    # with the warning.
    Scenario: With --base main, a colleague's new test reads as one you deleted, and the report opens with a warning
      Given Sources/Ledger/Rates.swift, the same at base and head, is:
        """swift
        public func euros(_ dollars: Double) -> Int { Int(dollars / 1.08) }
        """
      And Sources/Ledger/Rates.swift on main is now:
        """swift
        public func euros(_ dollars: Double) -> Int { Int((dollars / 1.08).rounded()) }
        """
      And Tests/LedgerTests/RateTests.swift on main is now:
        """swift
        import Testing
        import Ledger

        @Test func roundsToTheNearestEuro() { #expect(euros(3) == 3) }
        """
      And the command line has --base main
      And the tests give:
        | test                                 | R00  | R10    | R11  |
        | LedgerTests/roundsToTheNearestEuro() | PASS | FAIL@A |      |
        | LedgerTests/totals()                 | PASS |        | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                                 | finding                                | level           |
        | LedgerTests/roundsToTheNearestEuro() | X1 Deleted (silenced) instead of fixed | most-suspicious |
        | LedgerTests/totals()                 | U1 Held                                | neutral         |
      And the report mentions "base: 9d04e6b (given: main)"
      And in the report, "warning: `main` has 1 commit that `HEAD` doesn't have" comes before "1 most-suspicious"
      And in the comment, "`main` has 1 commit that `HEAD` doesn't have" comes before "1 most"

    # TD-Review takes the default branch from origin, which is the fork here. Its main is old, so the colleague's file reads
    # as this branch's work.
    Scenario: In a fork whose main is behind, a warning names the commit where the branch started
      Given Sources/Ledger/Rates.swift on main is now:
        """swift
        public let euro = 1.08
        """
      And origin is a fork that is behind, and the branch was made from upstream's main
      When the command is "td-review classify"
      Then it exits with 0
      And it prints the lines:
        """
        warning: 1 commit of `upstream/main` that `origin/main` doesn't have can be shown here as this branch's work. Pass `--base 9d04e6b` to compare with the commit where this branch left `upstream/main`
        """
      And it prints the lines:
        """
        Changed paths (2):
          production  modified  Sources/Ledger/Ledger.swift
          production  added     Sources/Ledger/Rates.swift
        """

    Scenario: In that fork, --base upstream/main leaves the colleague's file out
      Given Sources/Ledger/Rates.swift on main is now:
        """swift
        public let euro = 1.08
        """
      And origin is a fork that is behind, and the branch was made from upstream's main
      When the command is "td-review classify --base upstream/main"
      Then it does not mention "warning"
      And it prints the lines:
        """
        Changed paths (1):
          production  modified  Sources/Ledger/Ledger.swift
        """

  Rule: Without a default branch to compare with, TD-Review stops and says what to do

    # An automatic check on a server usually starts with such a clone.
    Scenario: A clone with one commit only
      Given the checkout is a clone with one commit only
      When the command is "td-review classify"
      Then it exits with 2
      And its errors have the lines:
        """
        error: no default branch to compare with: refs/remotes/origin/HEAD is not set and neither main nor master exists
        This copy has only part of the history. Fetch the rest with `git fetch --unshallow origin '+refs/heads/*:refs/remotes/origin/*'` (in GitHub's checkout action: `fetch-depth: 0`). If the main branch isn't `origin/main` or `origin/master`, then name it with `--base`
        """

    Scenario: The main branch has a name of its own, and there is no remote
      Given the main branch is called develop
      When the command is "td-review classify"
      Then it exits with 2
      And its errors have the lines:
        """
        Pass `--base <branch>` to name the branch to compare with
        """

    Scenario: The main branch has a name of its own, so --base names it
      Given the main branch is called develop
      When the command is "td-review classify --base develop"
      Then it exits with 0
      And it prints the lines:
        """
        Changed paths (1):
          production  modified  Sources/Ledger/Ledger.swift
        """

  Rule: With nothing to compare, TD-Review says so

    Scenario: On the default branch, td-review classify warns that nothing was compared
      When the command is "td-review classify --head main"
      Then it exits with 0
      And it prints the lines:
        """
        warning: base and head are the same commit, so nothing was compared (on the default branch? pass --base <rev>)
        """

    # Before the pull request was checked out, or after it was merged. A build and a test run could only say that nothing
    # changed.
    Scenario: On the default branch, td-review pr stops before it builds anything (E153)
      When the command is "td-review pr --head main"
      Then it exits with 2
      And it prints nothing but errors
      And its errors have the lines:
        """
        error: base and head are the same commit, so there is nothing to compare
        For a pull request, check it out first (gh pr checkout 12), then run td-review pr
        If it is merged already, name the commit that merged it: td-review pr --base <commit>~1 --head <commit>
        For your own work, commit it first, or name the commit it started from: td-review pr --base <commit>
        """

    Scenario: There is no package in the folder
      When the command is "td-review classify --package-path Tests"
      Then it exits with 2
      And its errors have the lines:
        """
        error: no Package.swift at Tests in base or head (D23)
        """
