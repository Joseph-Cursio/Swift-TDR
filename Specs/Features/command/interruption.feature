Feature: Stopping a run, and what it leaves behind

  A run takes minutes, so people press Control-C, which sends revid the signal SIGINT. revid then ends what it
  started, removes its folder in the temporary directory and writes no report (NFR-7, E13). Its exit code is the usual
  one for a command that a signal stopped: 128 and the signal's number. One case doesn't work yet, and is marked. Small
  folders without data, made by Swift's build tool, stay in the temporary directory after every run
  (https://github.com/Joseph-Cursio/Swift-TDR/issues/73).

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
      When the command "revid pr" is sent <signal> while it <stage>
      Then it exits with <code>
      And it prints nothing but errors
      And nothing it started is still running
      And its folder in the temporary directory is gone
      And the checkout is as it was

      Examples:
        | signal  | stage  | code |
        | SIGINT  | builds | 130  |
        | SIGTERM | tests  | 143  |

      # Closing the terminal's window sends SIGHUP (E132).
      Examples:
        | signal | stage | code |
        | SIGHUP | tests | 129  |

    # A test can start a server that puts itself in the background, in a session of its own. revid finds what to end by
    # the session, so it misses this one, though the README says that it ends everything it started. The server also
    # goes on after a run that ended by itself.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/63
    @wip
    Scenario: A test has started a server that detached itself
      Given the tests start a process that detaches itself
      When the command "revid pr" is sent SIGINT while it tests
      Then nothing it started is still running

  Rule: A run started with nohup goes on when the terminal's window is closed

    # nohup is the usual way to say so: it starts a command that ignores SIGHUP.
    Scenario: The terminal's window is closed on a run started with nohup
      When the command "nohup revid pr --tier 0" is sent SIGHUP while it tests
      Then it exits with 0
      And it mentions "0 of 1 tests change outcome"
      And nothing it started is still running
      And its folder in the temporary directory is gone

  Rule: A run that ends by itself ends all but a detached server, and removes its folder unless you ask to keep it

    Scenario: A finished run removes its folder and ends what it started
      When the command is "revid pr --tier 0"
      Then it exits with 0
      And nothing it started is still running
      And its folder in the temporary directory is gone
      And the checkout is as it was

    Scenario: With --keep-workspaces the folder stays, to look into
      When the command is "revid pr --tier 0 --keep-workspaces"
      Then it exits with 0
      And its folder in the temporary directory is still there

    Scenario: It stays after Control-C too
      When the command "revid pr --tier 0 --keep-workspaces" is sent SIGINT while it tests
      Then it exits with 130
      And nothing it started is still running
      And its folder in the temporary directory is still there
