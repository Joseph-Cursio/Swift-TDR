Feature: What the pull request's code can see

  `td-review pr` builds and runs the code of both commits on your machine, with your access to files and to the network.
  It is no sandbox, so run it only on code you would run yourself (NFR-9). What TD-Review does keep back are the variables
  of your shell, where many people have access tokens: the builds and the tests get only a short list (NFR-13).

  Background:
    Given Sources/Ledger/Rates.swift, the same at base and head, is:
      """swift
      public func isPractice(_ key: String) -> Bool { key.hasPrefix("practice-") }
      """
    And Tests/LedgerTests/RateTests.swift, the same at base and head, is:
      """swift
      import Foundation
      import Testing
      import Ledger

      @Test func hasARealKey() {
          let key = ProcessInfo.processInfo.environment["RATES_KEY"] ?? ""
          #expect(!isPractice(key))
      }
      """

  Rule: You are warned before anything is built

    Scenario: The warning is there while the first build runs, so you can still stop it
      When the command "td-review pr" is sent SIGINT while it builds
      Then it mentions "warning: td-review pr builds and runs the code of both commits"
      And it mentions "That code can read and change your files and use your network access"

  Rule: A variable of your shell that isn't on TD-Review's own list reaches the code only if you name it

    The list has what finds the toolchain, paths, the network and the language, such as PATH, HTTPS_PROXY and
    SSH_AUTH_SOCK. The last one leads to your SSH keys. The builds get all of it, but no proxy address with a login in
    it. The tests get only what finds the toolchain (NFR-13).

    # This keeps a token from code that prints or sends its variables. It doesn't stop code that looks for the token:
    # a process can read the variables of another one of the same user, TD-Review's too (E116).
    Scenario: A token isn't handed on
      Given the shell has the variable GITHUB_TOKEN with the value "not-a-real-token"
      When the command is "td-review pr --tier 0"
      Then neither the builds nor the tests get GITHUB_TOKEN

    # The failure's message has the key in it, as a real one may. A value of fewer than 8 characters would stay in the
    # report, as replacing "debug" or "1" everywhere would garble it.
    Scenario: --pass-env hands one on, and the report shows its name in place of its value
      Given the shell has the variable RATES_KEY with the value "practice-4711"
      And the tests give:
        | test                      | R00    | R11    |
        | LedgerTests/hasARealKey() | FAIL@A | FAIL@A |
      And the failures are:
        | test                      | cell | message                                          |
        | LedgerTests/hasARealKey() | R00  | Expectation failed: !isPractice("practice-4711") |
        | LedgerTests/hasARealKey() | R11  | Expectation failed: !isPractice("practice-4711") |
      When the command is "td-review pr --tier 0 --all --pass-env RATES_KEY"
      Then the builds and the tests get RATES_KEY
      And it mentions 'Expectation failed: !isPractice("<RATES_KEY>")'
      And it does not mention "practice-4711"

    # After "--pass-env $RATES_KEY", with the dollar sign, the shell has put the key itself there. So the message
    # doesn't repeat what it was given.
    Scenario Outline: TD-Review stops at <what>
      Given the shell has the variable RATES_KEY with the value "practice-4711"
      When the command is "td-review pr --pass-env <argument>"
      Then it exits with 2
      And it prints nothing but errors
      And it mentions "<error>"
      And it does not mention "practice-4711"

      Examples:
        | what                             | argument   | error                                     |
        | a variable that isn't set        | RATE_KEY   | is not the name of a variable that is set |
        | the value in place of the name   | $RATES_KEY | is not the name of a variable that is set |
        | a variable TD-Review sets itself | HOME       | --pass-env cannot pass HOME               |
