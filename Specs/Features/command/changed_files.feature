Feature: What TD-Review takes each changed file for

  `td-review classify` lists every file a pull request changes, with what TD-Review takes it for (IN-6). That decides which
  tests the pull request may affect, and whether it changes production code at all. It builds and runs nothing.

  # A change to a file TD-Review doesn't know may still affect a test, so TD-Review names the file in a warning. There are three
  # more kinds: the manifest (Package.swift and Package.resolved), a target that only tests use, and the settings of
  # tools, such as .td-review.yml and .swiftlint.yml.
  Scenario: Code, a test, a file beside the tests and a script each count as a different kind
    Given Sources/Ledger/Ledger.swift at base is:
      """swift
      public func total(_ values: [Int]) -> Int { values.reduce(0, +) }
      """
    And Sources/Ledger/Ledger.swift at head is:
      """swift
      public func total(_ values: [Int]) -> Int { values.reduce(into: 0) { $0 += $1 } }
      """
    And Tests/LedgerTests/LedgerTests.swift at base is:
      """swift
      import Testing
      import Ledger

      @Test func totals() { #expect(total([1, 2]) == 3) }
      """
    And Tests/LedgerTests/LedgerTests.swift at head is:
      """swift
      import Testing
      import Ledger

      @Test func totals() { #expect(total([1, 2, 3]) == 6) }
      """
    And Tests/LedgerTests/rates.json at head is:
      """json
      { "EUR": 1.08 }
      """
    And Scripts/release.py at head is:
      """python
      print("released")
      """
    When the command is "td-review classify"
    Then it exits with 0
    And it prints the lines:
      """
      Changed paths (4):
        other              added     Scripts/release.py
        production         modified  Sources/Ledger/Ledger.swift
        test               modified  Tests/LedgerTests/LedgerTests.swift
        resource/snapshot  added     Tests/LedgerTests/rates.json
      """
    And it mentions "warning: 1 changed path(s) not classified (IN-6): Scripts/release.py"

  # Without the option, both tests count as affected: a change to a helper affects every test of its target (CL-2).
  Scenario: Only the tests that call a changed helper, with --support-scope callgraph
    Given Tests/LedgerTests/Samples.swift at base is:
      """swift
      func sampleValues() -> [Int] { [1, 2] }
      """
    And Tests/LedgerTests/Samples.swift at head is:
      """swift
      func sampleValues() -> [Int] { [1, 2, 3] }
      """
    And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
      """swift
      import Testing
      import Ledger

      @Test func samples() { #expect(total(sampleValues()) > 0) }
      @Test func nothing() { #expect(total([]) == 0) }
      """
    When the command is "td-review classify --support-scope callgraph --all"
    Then it prints the lines:
      """
        support-affected  LedgerTests/samples()  support: 1 cause listed under LedgerTests
        unchanged         LedgerTests/nothing()  flags: narrowed
      """

  # Run TD-Review in the package's folder, or name it with --package-path.
  Scenario: The package is in a folder of the repository, and its paths start there
    Given the package is in Packages/Ledger
    And Packages/Ledger/Tests/LedgerTests/LedgerTests.swift at head is:
      """swift
      import Testing
      import Ledger

      @Test func totals() { #expect(total([1, 2]) == 3) }
      """
    When the command is "td-review classify"
    Then it prints the lines:
      """
      Changed paths (1):
        test  added  Tests/LedgerTests/LedgerTests.swift
      """
