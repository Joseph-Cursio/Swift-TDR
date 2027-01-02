Feature: Stopping a run, and what it leaves behind

  A run takes minutes, so people press Control-C, which sends TD-Review the signal SIGINT. TD-Review then ends what it
  started, removes its folder in the temporary directory and writes no report (NFR-7, E13). Its exit code is the usual
  one for a command that a signal stopped: 128 and the signal's number. After `kill -9` or a crash TD-Review can't do that,
  and `td-review clean` does it later (E135). One case doesn't work yet, and is marked.

  Swift's build tool leaves files in the temporary directory too. The lock files for the run's own folder go with it
  (E157). Small folders called `TemporaryDirectory.` and six characters stay after every run: every build with Swift 6
  leaves some (https://github.com/swiftlang/swift-driver/issues/1720), and nothing tells a run's from those of a build
  of yours that still needs them.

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

      @Test func totals() { #expect(total([1, 2]) == 3) }
      """

  Rule: A run that is stopped leaves nothing running, and removes its folder in the temporary directory

    Scenario Outline: <signal> while it <stage>
      When the command "td-review pr" is sent <signal> while it <stage>
      Then it exits with <code>
      And it prints nothing but errors
      And nothing it started is still running
      And its folder in the temporary directory is gone
      And the lock files of its builds are gone
      And the checkout is as it was

      Examples:
        | signal  | stage  | code |
        | SIGINT  | builds | 130  |
        | SIGTERM | tests  | 143  |

      # Closing the terminal's window sends SIGHUP (E132).
      Examples:
        | signal | stage | code |
        | SIGHUP | tests | 129  |

    # A test can start a server that puts itself in the background, in a session of its own. TD-Review finds what to end by
    # the session, so it misses this one, though the README says that it ends everything it started. The server also
    # goes on after a run that ended by itself.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/63
    @wip
    Scenario: A test has started a server that detached itself
      Given the tests start a process that detaches itself
      When the command "td-review pr" is sent SIGINT while it tests
      Then nothing it started is still running

  Rule: A run started with nohup goes on when the terminal's window is closed

    # nohup is the usual way to say so: it starts a command that ignores SIGHUP.
    Scenario: The terminal's window is closed on a run started with nohup
      When the command "nohup td-review pr --tier 0" is sent SIGHUP while it tests
      Then it exits with 0
      And it mentions "0 of 1 tests change outcome"
      And nothing it started is still running
      And its folder in the temporary directory is gone

  Rule: A run that ends by itself ends all but a detached server, and removes its folder unless you ask to keep it

    Scenario: A finished run removes its folder and ends what it started
      When the command is "td-review pr --tier 0"
      Then it exits with 0
      And nothing it started is still running
      And its folder in the temporary directory is gone
      And the lock files of its builds are gone
      And the checkout is as it was

    Scenario: With --keep-workspaces the folder stays, to look into
      When the command is "td-review pr --tier 0 --keep-workspaces"
      Then it exits with 0
      And its folder in the temporary directory is still there

    Scenario: It stays after Control-C too
      When the command "td-review pr --tier 0 --keep-workspaces" is sent SIGINT while it tests
      Then it exits with 130
      And nothing it started is still running
      And its folder in the temporary directory is still there

  Rule: After a run was killed, "td-review clean" ends what it left running and removes its folder

    A server that detached itself is the exception here as well: it goes on, and is named if it works in the folder.

    # `kill -9` leaves TD-Review no time for anything, and neither does a crash.
    Scenario: A run was killed while it tested
      Given the command "td-review pr" was killed while it tests
      When the command is "td-review clean"
      Then it exits with 0
      And it mentions "stopped "
      And nothing it started is still running
      And its folder in the temporary directory is gone
      And the lock files of its builds are gone

    Scenario: With --dry-run it only says what it would do
      Given the command "td-review pr" was killed while it tests
      When the command is "td-review clean --dry-run"
      Then it exits with 0
      And it mentions "would stop "
      And it mentions "would remove 1 run directory"
      And its folder in the temporary directory is still there

    Scenario: A run that was kept on purpose stays
      Given the command "td-review pr --tier 0 --keep-workspaces" has run
      When the command is "td-review clean"
      Then it exits with 0
      And it mentions "left 1 kept with --keep-workspaces"
      And its folder in the temporary directory is still there

    Scenario: With --kept, a run that was kept on purpose goes too
      Given the command "td-review pr --tier 0 --keep-workspaces" has run
      When the command is "td-review clean --kept"
      Then it exits with 0
      And its folder in the temporary directory is gone

    # It may point to anything, and everything in it would be removed as a run.
    Scenario: It does nothing if TD-Review's folder is a link, and says so
      Given TD-Review's folder in the temporary directory is a link to the package
      When the command is "td-review clean"
      Then it exits with 1
      And it mentions "is a link or not your own, so nothing was done"
      And the checkout is as it was
