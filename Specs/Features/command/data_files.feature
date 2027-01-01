Feature: Data files that tests read

  A test may read a table or a document from disk. The old tests should then see the old file, and the new tests the
  new one, just as with a helper in Swift. TD-Review does that for every file in a test target's folder. It can't know that
  a test reads a file from another folder, so `snapshots` in `.td-review.yml` has to name that one.

  In the first three examples a pull request makes shipping free from 50 on, no longer only above 50. The test compares
  the code with every row of a table, and the pull request adds the row for 50.

  Background:
    Given Sources/Ledger/Shipping.swift at base is:
      """swift
      public func shipping(for total: Int) -> Int { total > 50 ? 0 : 5 }
      """
    And Sources/Ledger/Shipping.swift at head is:
      """swift
      public func shipping(for total: Int) -> Int { total >= 50 ? 0 : 5 }
      """

  Rule: A file TD-Review knows as test data goes with the tests

    # The new table fails on the old code (R01) and passes on the new (R11). The table changed and the test didn't, so
    # the finding is one about support.
    Scenario: A table in the test target's folder shows what the pull request changes
      Given Tests/LedgerTests/ShippingTests.swift, the same at base and head, is:
        """swift
        import Foundation
        import Testing
        import Ledger

        @Test func everyRowHolds() throws {
            let table = try String(contentsOfFile: "Tests/LedgerTests/shipping.csv", encoding: .utf8)
            for row in table.split(separator: "\n") {
                let numbers = row.split(separator: ",").compactMap { Int($0) }
                #expect(shipping(for: numbers[0]) == numbers[1])
            }
        }
        """
      And Tests/LedgerTests/shipping.csv at base is:
        """
        49,5
        51,0
        """
      And Tests/LedgerTests/shipping.csv at head is:
        """
        49,5
        50,0
        51,0
        """
      And the tests give:
        | test                        | R00  | R01    | R10  | R11  |
        | LedgerTests/everyRowHolds() | PASS | FAIL@A | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                        | finding                  | level |
        | LedgerTests/everyRowHolds() | S4 Support discriminates | note  |

    # The setting is read from the base commit, so it helps the pull requests that come after it (CF-1).
    Scenario: A table in another folder goes with the tests if snapshots names it
      Given Tests/LedgerTests/ShippingTests.swift, the same at base and head, is:
        """swift
        import Foundation
        import Testing
        import Ledger

        @Test func everyRowHolds() throws {
            let table = try String(contentsOfFile: "Specs/shipping.csv", encoding: .utf8)
            for row in table.split(separator: "\n") {
                let numbers = row.split(separator: ",").compactMap { Int($0) }
                #expect(shipping(for: numbers[0]) == numbers[1])
            }
        }
        """
      And Specs/shipping.csv at base is:
        """
        49,5
        51,0
        """
      And Specs/shipping.csv at head is:
        """
        49,5
        50,0
        51,0
        """
      And .td-review.yml, the same at base and head, is:
        """yaml
        snapshots: ["Specs/**"]
        """
      And the tests give:
        | test                        | R00  | R01    | R10  | R11  |
        | LedgerTests/everyRowHolds() | PASS | FAIL@A | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                        | finding                  | level |
        | LedgerTests/everyRowHolds() | S4 Support discriminates | note  |

  Rule: Without the setting, a file outside the test targets stays with the code

    # TD-Review sees no changed test, so it never runs the new table on the old code, and the report counts the test as one
    # that shows nothing. The warning doesn't say that a test may read the file, or that there is a setting for it.
    # Should it, or should TD-Review look for the file's name in the tests?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/79
    @undecided
    Scenario: The same table shows nothing when the setting is missing
      Given Tests/LedgerTests/ShippingTests.swift, the same at base and head, is:
        """swift
        import Foundation
        import Testing
        import Ledger

        @Test func everyRowHolds() throws {
            let table = try String(contentsOfFile: "Specs/shipping.csv", encoding: .utf8)
            for row in table.split(separator: "\n") {
                let numbers = row.split(separator: ",").compactMap { Int($0) }
                #expect(shipping(for: numbers[0]) == numbers[1])
            }
        }
        """
      And Specs/shipping.csv at base is:
        """
        49,5
        51,0
        """
      And Specs/shipping.csv at head is:
        """
        49,5
        50,0
        51,0
        """
      And the tests give:
        | test                        | R00  | R11  |
        | LedgerTests/everyRowHolds() | PASS | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                        | finding | level   |
        | LedgerTests/everyRowHolds() | U1 Held | neutral |
      And the report mentions "warning: 1 changed path(s) not classified (IN-6): Specs/shipping.csv"

    # The document and the test's list both get a new name. TD-Review runs the new list with the old document and the old
    # list with the new document, so both fail. That reads as an expected value to confirm, though no behaviour changed.
    # With the setting above the test passes in all four cells. Should TD-Review see that the test reads
    # the document, or is the setting enough?
    # https://github.com/Joseph-Cursio/Swift-TDR/issues/79
    @undecided
    Scenario: A document and the list in its test change together, and that is a false alarm
      Given Specs/columns.txt at base is:
        """
        total
        """
      And Specs/columns.txt at head is:
        """
        total
        shipping
        """
      And Tests/LedgerTests/Columns.swift at base is:
        """swift
        let columns = ["total"]
        """
      And Tests/LedgerTests/Columns.swift at head is:
        """swift
        let columns = ["total", "shipping"]
        """
      And Tests/LedgerTests/ColumnTests.swift, the same at base and head, is:
        """swift
        import Foundation
        import Testing

        @Test func everyColumnIsListed() throws {
            let document = try String(contentsOfFile: "Specs/columns.txt", encoding: .utf8)
            #expect(document.split(separator: "\n").map(String.init) == columns)
        }
        """
      And the tests give:
        | test                              | R00  | R01    | R10    | R11  |
        | LedgerTests/everyColumnIsListed() | PASS | FAIL@A | FAIL@A | PASS |
      When the pull request is judged
      Then the tests' findings are:
        | test                              | finding                                    | level  |
        | LedgerTests/everyColumnIsListed() | S5 Expected value changed outside the test | verify |
