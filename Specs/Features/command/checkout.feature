Feature: Your copy of the code

  `td-review pr` and `td-review classify` read commits, not the files on disk (NFR-4). `td-review pr` builds each commit in a
  folder of its own. Both leave your checkout alone: its files, its index and its branches. An edit you haven't
  committed isn't checked, so they stop rather than let you think that it was (IN-3, D17).

  Background:
    Given Sources/Ledger/Ledger.swift, the same at base and head, is:
      """swift
      public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
      """
    And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
      """swift
      import Testing
      import Ledger

      @Test func totals() { #expect(total([1, 2]) == 3) }
      """

  Rule: A change to a file git tracks stops td-review pr and td-review classify, unless --head names the commit to check

    Scenario Outline: td-review <command>, with an edit that isn't committed
      Given the checkout has an edited Sources/Ledger/Ledger.swift:
        """swift
        public func total(_ values: [Int]) -> Int { values.reduce(1, +) }
        """
      When the command is "td-review <command>"
      Then it exits with 2
      And it prints nothing but errors
      And its errors have the lines:
        """
          Sources/Ledger/Ledger.swift
        """
      And it mentions "working tree has uncommitted changes (IN-3)"
      And the checkout is as it was

      Examples:
        | command  |
        | pr       |
        | classify |

    Scenario: A new file that was added with git add
      Given the checkout has a staged Tests/LedgerTests/RefundTests.swift:
        """swift
        import Testing
        import Ledger

        @Test func refunds() { #expect(total([5, -5]) == 0) }
        """
      When the command is "td-review classify"
      Then it exits with 2
      And its errors have the lines:
        """
          Tests/LedgerTests/RefundTests.swift
        """

    Scenario: The commit is named, so the edit is left out
      Given the checkout has an edited Tests/LedgerTests/LedgerTests.swift:
        """swift
        import Testing
        import Ledger

        @Test func empty() { #expect(total([]) == 0) }
        """
      When the command is "td-review classify --head pull-request --all"
      Then it exits with 0
      And it mentions "LedgerTests/totals()"
      And it does not mention "LedgerTests/empty()"
      And the checkout is as it was

  Rule: td-review pr and td-review classify leave out a new file that was never added to git

    # It is easy to forget "git add", and the report then says nothing of the new test. Should TD-Review warn that it left
    # out a Swift file of the package?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/89
    @undecided
    Scenario: A new test file isn't added yet
      Given the checkout has an untracked Tests/LedgerTests/RefundTests.swift:
        """swift
        import Testing
        import Ledger

        @Test func refunds() { #expect(total([5, -5]) == 0) }
        """
      When the command is "td-review classify --all"
      Then it exits with 0
      And it mentions "LedgerTests/totals()"
      And it does not mention "refunds()"
      And it does not mention "RefundTests.swift"

    # td-review inventory compares nothing. It lists the tests of the files on disk (D26).
    Scenario: td-review inventory lists its tests all the same
      Given the checkout has an untracked Tests/LedgerTests/RefundTests.swift:
        """swift
        import Testing
        import Ledger

        @Test func refunds() { #expect(total([5, -5]) == 0) }
        """
      When the command is "td-review inventory"
      Then it exits with 0
      And it mentions "LedgerTests/refunds()"
      And the checkout is as it was

  Rule: An edit can be checked before you commit it

    # `git stash create` makes a commit of the edits. Your files, what you staged and your branches stay as they are.
    # A new file needs "git add" first. The error message above doesn't name this way.
    Scenario: A commit that git stash create makes has the edit
      Given the checkout has an edited Tests/LedgerTests/LedgerTests.swift:
        """swift
        import Testing
        import Ledger

        @Test func empty() { #expect(total([]) == 0) }
        """
      When the command is 'td-review classify --head "$(git stash create)"'
      Then it exits with 0
      And it mentions "LedgerTests/empty()"

    # IN-3 promises this option, and it isn't built (D17). Until then the error message offers to commit the edit, to
    # stash it or to name another commit. The last two leave out the very change you want checked.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/88
    @wip
    Scenario: --include-worktree includes the edit
      Given the checkout has an edited Tests/LedgerTests/LedgerTests.swift:
        """swift
        import Testing
        import Ledger

        @Test func empty() { #expect(total([]) == 0) }
        """
      When the command is "td-review classify --include-worktree"
      Then it exits with 0
      And it mentions "LedgerTests/empty()"
      And the checkout is as it was
