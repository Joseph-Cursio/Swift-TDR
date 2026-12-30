Feature: What a run cost

  Every report ends with how long each part of the run took (E94). It tells you why a run was slow, and how it compares
  with an ordinary build and test of the new code (NFR-15). The times stand apart from the rest because they differ
  from one run to the next.

  Scenario: Each arm's time is given, and the total as a multiple of an ordinary build and test
    Given the arms took, in seconds:
      | arm | build | tests | repeats |
      | R00 | 40    | 5     | 4       |
      | R01 | 6     | 1     | 2       |
      | R10 | 5     | 1     | 2       |
      | R11 | 42    | 6     | 4       |
    And the whole run took 120 seconds
    When the time is written down
    Then the timing has the lines:
      """
      R00 49.0 s: build 40.0 s (1 build), swift-testing 5.0 s (1 run), EX-5 repeats 4.0 s (1 process)
      R01 9.0 s: build 6.0 s (1 build), swift-testing 1.0 s (1 run), EX-5 repeats 2.0 s (1 process)
      R10 8.0 s: build 5.0 s (1 build), swift-testing 1.0 s (1 run), EX-5 repeats 2.0 s (1 process)
      R11 52.0 s: build 42.0 s (1 build), swift-testing 6.0 s (1 run), EX-5 repeats 4.0 s (1 process)
      """
    And the timing has the lines:
      """
      total 120.0 s
      head build+test 48.0 s (R11's resolution, first build and own test run, in a fresh build directory; NFR-15, SM-8)
      multiplier 2.50× (total ÷ head build+test, SM-8)
      """

  # Without an ordinary build and test there is nothing to compare the cost with.
  Scenario: If the new code doesn't build, there is no multiplier
    Given the arms took, in seconds:
      | arm | build | tests |
      | R00 | 40    | 5     |
      | R11 | 12    |       |
    And the whole run took 60 seconds
    When the time is written down
    Then the timing has the lines:
      """
      head build+test: not measured, since R11 did not build and run its tests (SM-8)
      """
    And the timing does not mention "multiplier"

  # A laptop that sleeps during a run makes it look slow, so the report says how much of the time was sleep.
  Scenario: Time that the computer slept is given apart
    Given the arms took, in seconds:
      | arm | build | tests |
      | R00 | 40    | 5     |
      | R11 | 940   | 5     |
    And the whole run took 1000 seconds, 900 of them asleep
    When the time is written down
    Then the timing mentions "asleep 900.0 s of the total: the machine slept during the run"
