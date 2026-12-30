Feature: A repository with several packages

  revid judges one package at a time: the one in the folder you run it in, or the one `--package-path` names. It writes
  out the whole repository, so a package can use the one next to it, as Ledger uses Money here. But the report speaks
  only of the files in the package's own folder.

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
      When the command is "revid classify --package-path ../Money"
      Then it prints the lines:
        """
        Changed paths (1):
          production  modified  Sources/Money/Money.swift
        """

    # revid looks for edits in the whole repository (IN-3): a package may use files outside its own folder, as here.
    Scenario: An edit elsewhere in the repository that isn't committed stops revid too
      Given Packages/Money/Sources/Money/Money.swift, the same at base and head, is:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100).\(cents % 100)" }
        """
      And the checkout has an edited Packages/Money/Sources/Money/Money.swift:
        """swift
        public func written(cents: Int) -> String { "\(cents / 100),\(cents % 100)" }
        """
      When the command is "revid classify"
      Then it exits with 2
      And its errors have the lines:
        """
          Packages/Money/Sources/Money/Money.swift
        """

  Rule: The report says when the pull request also changes a package next to this one

    # The new Money is built and tested, but the report never names it, and says "no production hunks" under WHERE TO
    # LOOK. The report also says that both sides had the "same trees". A test that fails while nothing seems to have
    # changed looks like a flaky one. IN-6 promises that every changed path is listed.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/84
    @wip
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
      Then the report mentions "Packages/Money"

    # Money's code changes too, so this is no "Test-only PR". revid says so all the same, and adds the suspicious
    # finding "Test-only change moved outcomes", which blames the new test.
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/84
    @wip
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
