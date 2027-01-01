Feature: A repository with several packages

  TD-Review judges one package at a time: the one in the folder you run it in, or the one `--package-path` names. It writes
  out the whole repository, so a package can use the one next to it, as Ledger uses Money here. The report judges only
  the files in the package's own folder, and names the changed files outside it.

  Background:
    Given the package is in Packages/Ledger
    And Packages/Ledger/Package.swift, the same at base and head, is:
      """swift
      // swift-tools-version: 6.0
      import PackageDescription

      let package = Package(
          name: "Ledger",
          products: [.library(name: "Ledger", targets: ["Ledger"])],
          dependencies: [.package(path: "../Money")],
          targets: [
              .target(name: "Ledger", dependencies: ["Money"]),
              .testTarget(name: "LedgerTests", dependencies: ["Ledger"]),
          ]
      )
      """
    And Packages/Ledger/Sources/Ledger/Receipt.swift, the same at base and head, is:
      """swift
      import Money

      public func receipt(cents: Int) -> String { "Total: " + written(cents: cents) }
      """
    And Packages/Ledger/Tests/LedgerTests/ReceiptTests.swift, the same at base and head, is:
      """swift
      import Testing
      import Ledger

      @Test func writesTheTotal() { #expect(receipt(cents: 1250) == "Total: 12.50") }
      """
    And Packages/Money/Package.swift, the same at base and head, is:
      """swift
      // swift-tools-version: 6.0
      import PackageDescription

      let package = Package(
          name: "Money",
          products: [.library(name: "Money", targets: ["Money"])],
          targets: [.target(name: "Money")]
      )
      """

  Rule: Each package is judged by itself

    Scenario: The change is listed for the package whose folder it is in
      Given Packages/Money/Sources/Money/Money.swift at base is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100).\(cents % 100)" }
        """
      And Packages/Money/Sources/Money/Money.swift at head is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100),\(cents % 100)" }
        """
      When the command is "td-review classify --package-path ../Money"
      Then it prints the lines:
        """
        Changed paths (1):
          production  modified  Sources/Money/Money.swift
        """

    # TD-Review looks for edits in the whole repository (IN-3): a package may use files outside its own folder, as here.
    Scenario: An edit elsewhere in the repository that isn't committed stops TD-Review too
      Given Packages/Money/Sources/Money/Money.swift, the same at base and head, is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100).\(cents % 100)" }
        """
      And the checkout has an edited Packages/Money/Sources/Money/Money.swift:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100),\(cents % 100)" }
        """
      When the command is "td-review classify"
      Then it exits with 2
      And its errors have the lines:
        """
          Packages/Money/Sources/Money/Money.swift
        """

  Rule: The report says when the pull request also changes a package next to this one

    # The new Money is built and tested, so without its name a test that fails while nothing seems to have changed would
    # look like a flaky one.
    Scenario: A change to Money breaks a test of Ledger, and the report names Money's folder
      Given Packages/Money/Sources/Money/Money.swift at base is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100).\(cents % 100)" }
        """
      And Packages/Money/Sources/Money/Money.swift at head is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100),\(cents % 100)" }
        """
      And the tests give:
        | test                         | R00  | R11    |
        | LedgerTests/writesTheTotal() | PASS | FAIL@A |
      When the pull request is judged
      Then the report mentions "1 changed file is outside this package"
      And the report shows where to look:
        """
          no production hunks in this package
          changed outside this package: Packages/Money/Sources/Money/Money.swift
        """

    # Money's code changes too, so this is no "Test-only PR" (C3), and the new test needn't be what broke the other (C2).
    Scenario: With a new test in Ledger, it isn't called a test-only pull request
      Given Packages/Money/Sources/Money/Money.swift at base is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100).\(cents % 100)" }
        """
      And Packages/Money/Sources/Money/Money.swift at head is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100),\(cents % 100)" }
        """
      And Packages/Ledger/Tests/LedgerTests/PrefixTests.swift at head is:
        """swift
        import Testing
        import Ledger

        @Test func startsWithTotal() { #expect(receipt(cents: 1250).hasPrefix("Total: ")) }
        """
      And the tests give:
        | test                          | R00  | R01  | R11    |
        | LedgerTests/startsWithTotal() |      | PASS | PASS   |
        | LedgerTests/writesTheTotal()  | PASS |      | FAIL@A |
      When the pull request is judged
      Then the report does not mention "Test-only"
      And the run's findings are:
        | rule | level      | title                                                  | evidence                                                                           | tests                        |
        | C2   | suspicious | Only tests changed in this package, yet outcomes moved | 1 test(s) read differently in R00 and R11; 1 file outside this package changed too | LedgerTests/writesTheTotal() |
        | C3   | neutral    | Only tests changed in this package                     | 1 file outside this package changed too                                            |                              |

    Scenario: The list of changed files names them too
      Given Packages/Money/Sources/Money/Money.swift at base is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100).\(cents % 100)" }
        """
      And Packages/Money/Sources/Money/Money.swift at head is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100),\(cents % 100)" }
        """
      When the command is "td-review classify"
      Then it prints the lines:
        """
        warning: 1 changed file is outside this package, whose tests may run it; only the package's own are judged (IN-6): Packages/Money/Sources/Money/Money.swift

        Changed paths (0):
        """
