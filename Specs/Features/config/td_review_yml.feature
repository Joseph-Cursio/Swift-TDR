Feature: The .td-review.yml file

  A `.td-review.yml` at the package root sets a run's defaults (CF-1). Its values come from the base commit's
  copy, here 3f1c2ab, so a pull request can't change the settings it is judged by.

  Rule: The file sets any of seven keys

    Scenario: Every key set
      Given the .td-review.yml:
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
        | setting      | value                                     | source                         |
        | known_flaky  | AppTests.ClockTests/expiresAfterTimeout() | .td-review.yml at base 3f1c2ab |
        | pinned       | FEATURE_FLAGS=off                         | .td-review.yml at base 3f1c2ab |
        | repeat       | 5                                         | .td-review.yml at base 3f1c2ab |
        | snapshots    | **/__Snapshots__/**                       | .td-review.yml at base 3f1c2ab |
        | test_support | TestHelpers, Fixtures                     | .td-review.yml at base 3f1c2ab |
        | tier         | 1                                         | .td-review.yml at base 3f1c2ab |
        | watchdog     | 90.5                                      | .td-review.yml at base 3f1c2ab |

    Scenario: No file
      Given no .td-review.yml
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
      Given the .td-review.yml:
        """yaml
        # Nothing yet.
        """
      When the configuration is read
      Then the setting tier is "2", from "profile default"

    Scenario: A YAML alias reads as what it names
      Given the .td-review.yml:
        """yaml
        test_support: &helpers [TestHelpers]
        known_flaky: *helpers
        """
      When the configuration is read
      Then the setting known_flaky is "TestHelpers", from ".td-review.yml at base 3f1c2ab"

  Rule: The command line wins over the file, and the file over the defaults

    Scenario Outline: <key> in the file and on the command line
      Given the .td-review.yml:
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
      Given the .td-review.yml:
        """yaml
        tier: 1
        repeat: 5
        """
      And the command line has --tier 0
      When the configuration is read
      Then the setting tier is "0", from "command line (--tier)"
      And the setting repeat is "5", from ".td-review.yml at base 3f1c2ab"
      And the setting watchdog is "120", from "profile default"

  Rule: A file TD-Review can't use is an error that says what is wrong and where

    Scenario: An unknown key
      Given the .td-review.yml:
        """yaml
        tier: 1
        repeats: 4
        """
      When the configuration is read
      Then TD-Review refuses it at line 2: "unknown key `repeats`; the keys are `known_flaky`, `pinned`, `repeat`, `snapshots`, `test_support`, `tier`, `watchdog` (CF-1)"

    # The line is the repeated key's, which is where a reader would look for the mistake (E57).
    Scenario: A key set twice
      Given the .td-review.yml:
        """yaml
        repeat: 3
        tier: 1
        tier: 2
        """
      When the configuration is read
      Then TD-Review refuses it at line 3: "`tier` is set twice"

    Scenario Outline: A wrong value: <setting>
      Given the .td-review.yml:
        """yaml
        # A comment, so the line at fault is not the first.
        <setting>
        """
      When the configuration is read
      Then TD-Review refuses it at line 2: "<error>"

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

    # TD-Review sets these variables itself in every test process (EX-11, E61).
    Scenario: A variable TD-Review sets itself
      Given the .td-review.yml:
        """yaml
        pinned:
          TZ: Europe/Paris
        """
      When the configuration is read
      Then TD-Review refuses it at line 2: "`pinned` cannot set TZ: TD-Review sets it in every test process (EX-11); reserved: CFFIXED_USER_HOME, DEVELOPER_DIR, HOME, LC_ALL, LOGNAME, PATH, SDKROOT, SWIFTLY_BIN_DIR, SWIFTLY_HOME_DIR, SWIFTLY_TOOLCHAINS_DIR, SWIFT_DETERMINISTIC_HASHING, TMPDIR, TOOLCHAINS, TZ, USER"

  # The tool was called revid until it got its name (E150). A settings file that is passed over in silence would be
  # worse than a stop.
  Rule: With only the former name, .revid.yml, the file is never ignored without a word

    Scenario: Only the former name is there
      Given no .td-review.yml
      And a .revid.yml, as the file was called before:
        """yaml
        tier: 1
        """
      When the configuration is read
      Then TD-Review stops with ".revid.yml at base 3f1c2ab: TD-Review was called revid, and its settings file is now .td-review.yml. Rename it on the base branch and bring this branch up to date, or pass the file your checkout has with --config"

    # For a branch that still has the old file. The pull request that renames it takes --config .td-review.yml.
    Scenario: It is passed with --config
      Given no .td-review.yml
      And a .revid.yml, as the file was called before:
        """yaml
        tier: 1
        """
      And the command line has --config .revid.yml
      When the configuration is read
      Then the setting tier is "1", from "--config"

    Scenario: Both are there
      Given the .td-review.yml:
        """yaml
        tier: 0
        """
      And a .revid.yml, as the file was called before:
        """yaml
        tier: 1
        """
      When the configuration is read
      Then the setting tier is "0", from ".td-review.yml at base 3f1c2ab"

    Scenario: The pull request leaves only the former name
      Given the .td-review.yml:
        """yaml
        tier: 0
        """
      And no .td-review.yml at head
      And a .revid.yml, as the file was called before:
        """yaml
        tier: 1
        """
      When the configuration is read
      Then the setting tier is "0", from ".td-review.yml at base 3f1c2ab"
      And TD-Review gives the warnings:
        """
        the PR leaves .revid.yml and no .td-review.yml: once it is merged, TD-Review stops until the file is renamed to .td-review.yml
        the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the change applies once it is merged, or now with --config
        """
