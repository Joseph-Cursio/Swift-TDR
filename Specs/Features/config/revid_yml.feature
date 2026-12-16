Feature: The .revid.yml file

  A `.revid.yml` at the package root sets a run's defaults (CF-1). Its values come from the base commit's
  copy, here 3f1c2ab, so a pull request can't change the settings it is judged by.

  Rule: The file sets any of seven keys

    Scenario: Every key set
      Given the .revid.yml:
        """yaml
        tier: 1
        repeat: 5
        watchdog: 90.5
        test_support: [TestHelpers, Fixtures]
        snapshots: ["**/__Snapshots__/**"]
        known_flaky:
          - AppTests.ClockTests/expiresAfterTimeout()
        pinned:
          FEATURE_FLAGS: "off"
        """
      When the configuration is read
      Then the settings are:
        | setting      | value                                     | source                     |
        | known_flaky  | AppTests.ClockTests/expiresAfterTimeout() | .revid.yml at base 3f1c2ab |
        | pinned       | FEATURE_FLAGS=off                         | .revid.yml at base 3f1c2ab |
        | repeat       | 5                                         | .revid.yml at base 3f1c2ab |
        | snapshots    | **/__Snapshots__/**                       | .revid.yml at base 3f1c2ab |
        | test_support | TestHelpers, Fixtures                     | .revid.yml at base 3f1c2ab |
        | tier         | 1                                         | .revid.yml at base 3f1c2ab |
        | watchdog     | 90.5                                      | .revid.yml at base 3f1c2ab |

    Scenario: No file
      Given no .revid.yml
      When the configuration is read
      Then the settings are:
        | setting      | value | source          |
        | known_flaky  | none  | profile default |
        | pinned       | none  | profile default |
        | repeat       | 3     | profile default |
        | snapshots    | none  | profile default |
        | test_support | none  | profile default |
        | tier         | 2     | profile default |
        | watchdog     | 120   | profile default |

    Scenario: A file that sets nothing
      Given the .revid.yml:
        """yaml
        # Nothing yet.
        """
      When the configuration is read
      Then the setting tier is "2", from "profile default"

    Scenario: A YAML alias reads as what it names
      Given the .revid.yml:
        """yaml
        test_support: &helpers [TestHelpers]
        known_flaky: *helpers
        """
      When the configuration is read
      Then the setting known_flaky is "TestHelpers", from ".revid.yml at base 3f1c2ab"

  Rule: The command line wins over the file, and the file over the defaults

    Scenario Outline: <key> in the file and on the command line
      Given the .revid.yml:
        """yaml
        <key>: <file>
        """
      And the command line has <option> <typed>
      When the configuration is read
      Then the setting <key> is "<typed>", from "command line (<option>)"

      Examples:
        | key      | file | option     | typed |
        | tier     | 1    | --tier     | 0     |
        | repeat   | 5    | --repeat   | 7     |
        | watchdog | 30   | --watchdog | 45    |

    Scenario: Each setting is decided on its own
      Given the .revid.yml:
        """yaml
        tier: 1
        repeat: 5
        """
      And the command line has --tier 0
      When the configuration is read
      Then the setting tier is "0", from "command line (--tier)"
      And the setting repeat is "5", from ".revid.yml at base 3f1c2ab"
      And the setting watchdog is "120", from "profile default"

  Rule: A file revid can't use is an error that says what is wrong and where

    Scenario: An unknown key
      Given the .revid.yml:
        """yaml
        tier: 1
        repeats: 4
        """
      When the configuration is read
      Then revid refuses it at line 2: "unknown key `repeats`; the keys are `known_flaky`, `pinned`, `repeat`, `snapshots`, `test_support`, `tier`, `watchdog` (CF-1)"

    # The line is the first `tier`'s, not the repeated one's, which is where a reader would look for the mistake.
    # E57 says only that the error has the key's line.
    @undecided
    Scenario: A key set twice
      Given the .revid.yml:
        """yaml
        repeat: 3
        tier: 1
        tier: 2
        """
      When the configuration is read
      Then revid refuses it at line 2: "`tier` is set twice"

    Scenario Outline: A wrong value: <setting>
      Given the .revid.yml:
        """yaml
        # A comment, so the line at fault is not the first.
        <setting>
        """
      When the configuration is read
      Then revid refuses it at line 2: "<error>"

      Examples: Numbers
        | setting      | error                                           |
        | tier: two    | `tier` must be a whole number from 0 to 2       |
        | tier: 3      | `tier` must be a whole number from 0 to 2       |
        | tier: 1.5    | `tier` must be a whole number from 0 to 2       |
        | repeat: 0    | `repeat` must be a whole number from 1 to 100   |
        | repeat: 101  | `repeat` must be a whole number from 1 to 100   |
        | watchdog: 0  | `watchdog` must be a positive number of seconds |
        | watchdog: no | `watchdog` must be a positive number of seconds |

      Examples: Lists and mappings
        | setting                | error                                                                      |
        | snapshots: "*.png"     | `snapshots` must be a list                                                 |
        | known_flaky: [""]      | expected a string in `known_flaky`, found an empty value                   |
        | test_support: [[A, B]] | expected a string in `test_support`, found a list                          |
        | pinned: [A]            | `pinned` must be a mapping of variable names to values                     |
        | pinned: {1BAD: x}      | `1BAD` is not a variable name (letters, digits and `_`, not first a digit) |
        | - tier                 | the file must be a mapping of keys to values                               |

    # revid sets these variables itself in every test process (EX-11, E61). E57 says every error names its line, and
    # this one names only the variable: it is found after the file is read, when the lines are no longer known.
    @undecided
    Scenario: A variable revid sets itself
      Given the .revid.yml:
        """yaml
        pinned:
          TZ: Europe/Paris
        """
      When the configuration is read
      Then revid refuses it, naming no line: "`pinned` cannot set TZ: revid sets it in every test process (EX-11); reserved: CFFIXED_USER_HOME, DEVELOPER_DIR, HOME, LC_ALL, LOGNAME, PATH, SDKROOT, SWIFT_DETERMINISTIC_HASHING, TMPDIR, TOOLCHAINS, TZ, USER"
