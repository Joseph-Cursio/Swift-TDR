Feature: The list of a package's tests

  `td-review inventory` lists every test the package declares, by the name TD-Review knows it by (ID-1, D26). It builds and runs
  nothing, so it takes a second. Use it to find the name to put in `known_flaky`, or to see whether TD-Review finds a test.

  Rule: Every test has one line, whichever framework it uses

    # A test with arguments is one test, however many values it runs with.
    Scenario: Swift Testing, XCTest and a test with arguments
      Given Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing
        import XCTest

        @Test func totals() {}

        @Suite struct RateTests {
            @Test(arguments: ["EUR", "USD"]) func rate(_ currency: String) {}
        }

        final class OldTests: XCTestCase {
            func testTotal() {}
        }
        """
      When the command is "td-review inventory"
      Then it exits with 0
      And it mentions "3 tests (1 xctest · 2 swift-testing)"
      And it mentions "LedgerTests/totals()"
      And it mentions "LedgerTests.RateTests/rate(_:)"
      And it mentions "LedgerTests.OldTests/testTotal"

    # Without their files the two would have one name (ID-3).
    Scenario: Two private tests of one name are told apart by their files
      Given Tests/LedgerTests/Invoices.swift, the same at base and head, is:
        """swift
        import Testing

        @Test private func totals() {}
        """
      And Tests/LedgerTests/Refunds.swift, the same at base and head, is:
        """swift
        import Testing

        @Test private func totals() {}
        """
      When the command is "td-review inventory"
      Then it mentions "LedgerTests/totals() (Tests/LedgerTests/Invoices.swift)"
      And it mentions "LedgerTests/totals() (Tests/LedgerTests/Refunds.swift)"

  Rule: It reads Package.swift without running it, and says so when that isn't enough

    # The manifest computes its targets. TD-Review then goes by the usual folders, Tests/<target>.
    Scenario: The targets are computed
      Given Package.swift, the same at base and head, is:
        """swift
        // swift-tools-version: 6.0
        import PackageDescription

        let names = ["Ledger", "Invoice"]
        let package = Package(name: "Ledger", targets: names.map { .testTarget(name: $0 + "Tests") })
        """
      And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
        """swift
        import Testing

        @Test func totals() {}
        """
      When the command is "td-review inventory"
      Then it exits with 0
      And it mentions "LedgerTests/totals()"
      And it mentions "note: targets mapped by SwiftPM convention; Package.swift is not static"
