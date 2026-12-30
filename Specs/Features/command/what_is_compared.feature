Feature: Which two commits are compared

  Without `--base`, revid compares the last commit of the branch you are on with the commit where the branch left the
  default branch (IN-1). So what other people changed on main since then doesn't count as yours. The first lines of
  `revid classify`, and the provenance of `revid pr`, say which two commits were compared and why.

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
      When the command is "revid classify"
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

  Rule: If the base isn't where the branch left the project's main, other people's changes can look like the branch's

    # `--base main` means main's last commit. The colleague's new file then reads as one this branch removes. `git diff
    # main...` and GitHub compare with the commit where the branch left main. Should revid do so too, or warn?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/90
    @undecided
    Scenario: With --base main, a colleague's new file reads as one the branch deletes
      Given Sources/Ledger/Rates.swift on main is now:
        """swift
        public let euro = 1.08
        """
      When the command is "revid classify --base main"
      Then it prints the lines:
        """
        Changed paths (2):
          production  modified  Sources/Ledger/Ledger.swift
          production  deleted   Sources/Ledger/Rates.swift
        """

    # The colleague's commit fixes a bug and adds a test for it. The branch has neither, so the test reads as one that
    # this branch deleted to hide the bug: the harshest finding, for a change of one other line. Should revid warn that
    # main has commits which the branch hasn't?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/90
    @undecided
    Scenario: With --base main, a colleague's new test reads as one you deleted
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

    # revid takes the default branch from origin, which is the fork here. Its main is old, so the colleague's file reads
    # as this branch's work. Git knows that the branch was made from upstream's main. Should revid use that?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/90
    @undecided
    Scenario: A fork whose main is behind
      Given Sources/Ledger/Rates.swift on main is now:
        """swift
        public let euro = 1.08
        """
      And origin is a fork that is behind, and the branch was made from upstream's main
      When the command is "revid classify"
      Then it prints the lines:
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
      When the command is "revid classify --base upstream/main"
      Then it prints the lines:
        """
        Changed paths (1):
          production  modified  Sources/Ledger/Ledger.swift
        """

  Rule: Without a default branch to compare with, revid stops

    # An automatic check on a server usually starts with such a clone. The message names a git command that failed, and
    # says neither to pass `--base` nor to fetch the rest of the history. What should revid tell the reader to do?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/90
    @undecided
    Scenario: A clone with one commit only
      Given the checkout is a clone with one commit only
      When the command is "revid classify"
      Then it exits with 2
      And it mentions "refs/remotes/origin/HEAD is not set and neither main nor master exists"
      And it does not mention "--base"

    Scenario: The main branch has a name of its own, so --base names it
      Given the main branch is called develop
      When the command is "revid classify --base develop"
      Then it exits with 0
      And it prints the lines:
        """
        Changed paths (1):
          production  modified  Sources/Ledger/Ledger.swift
        """

  Rule: With nothing to compare, revid says so

    Scenario: On the default branch, revid classify warns that nothing was compared
      When the command is "revid classify --head main"
      Then it exits with 0
      And it prints the lines:
        """
        warning: base and head are the same commit, so nothing was compared (on the default branch? pass --base <rev>)
        """

    Scenario: There is no package in the folder
      When the command is "revid classify --package-path Tests"
      Then it exits with 2
      And its errors have the lines:
        """
        error: no Package.swift at Tests in base or head (D23)
        """
