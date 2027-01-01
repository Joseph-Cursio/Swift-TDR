import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// WL-1, E45: the names a test version references through its body, context and helpers.
@Suite("Referenced names: body, DNC context and helpers, without locals (WL-1, E45)")
struct SwiftReferenceCollectorTests {
    private static func names(
        of key: TestKey,
        files: [SourceFile],
        manifest: String? = nil
    ) throws -> Set<String> {
        let side = LinkageFixture.side(.head, manifest: manifest, files: files)
        let entry = try #require(side.entry(of: key, span: nil))
        return SwiftReferenceCollector.names(of: entry, in: side)
    }

    @Test("Local bindings and closure parameters are excluded; members, types and calls are kept")
    func localsExcluded() throws {
        let source = """
            import Testing
            @testable import Ledger

            @Suite struct MoneyTests {
                let fixture = Fixtures.standard

                @Test func rounds() {
                    let rounded = 3
                    let doubled = [1, 2].map { total in total * 2 }
                    #expect(Money(cents: rounded).isZero == false)
                    #expect(doubled.count == 2)
                }

                func unrelated() -> Int { Exchange.rate }
            }
            """
        let names = try Self.names(
            of: LinkageFixture.key("rounds()", suite: "MoneyTests"),
            files: [SourceFile(path: "Tests/LedgerTests/MoneyTests.swift", contents: source)]
        )
        #expect(names.isSuperset(of: ["Money", "isZero", "map", "count", "Fixtures", "standard", "Suite", "Test"]))
        #expect(names.isDisjoint(with: ["rounded", "doubled", "total", "Exchange", "rate"]))
    }

    @Test("A helper in a test-support target is followed, and the names it reaches in turn")
    func helperAcrossSupportTarget() throws {
        let test = """
            import Testing

            @Suite struct LedgerTests {
                @Test func balances() {
                    #expect(makeLedger().isBalanced)
                }
            }
            """
        let builders = """
            import Ledger

            public func makeLedger() -> Ledger {
                Ledger(entries: sampleEntries())
            }

            func sampleEntries() -> [Entry] {
                [Entry(amount: total(of: []))]
            }

            func neverCalled() -> Int { convert(1) }
            """
        let names = try Self.names(
            of: LinkageFixture.key("balances()", suite: "LedgerTests"),
            files: [
                SourceFile(path: "Tests/LedgerTests/LedgerTests.swift", contents: test),
                SourceFile(path: "Sources/TestKit/Builders.swift", contents: builders),
            ],
            manifest: LinkageFixture.staticManifest
        )
        #expect(names.isSuperset(of: ["makeLedger", "isBalanced", "Ledger", "sampleEntries", "Entry", "total"]))
        #expect(!names.contains("convert"))
    }

    @Test("Helpers that call each other are each read once (the visited set), with no depth cap")
    func helperCycle() throws {
        let source = """
            import Testing

            func ping(_ count: Int) -> Int { count == 0 ? 0 : pong(count - 1) }
            func pong(_ count: Int) -> Int { count == 0 ? depth() : ping(count - 1) }

            @Suite struct CycleTests {
                @Test func cycles() {
                    #expect(ping(3) >= 0)
                }
            }
            """
        let names = try Self.names(
            of: LinkageFixture.key("cycles()", suite: "CycleTests"),
            files: [SourceFile(path: "Tests/LedgerTests/CycleTests.swift", contents: source)]
        )
        #expect(names.isSuperset(of: ["ping", "pong", "depth"]))
        #expect(!names.contains("count"))
    }

    @Test("Another test is not a helper: a call reaches what it names, its name alone does not (E123)", arguments: [
        ("second() == ()", true), ("Pair().second == 2", false),
    ])
    func testsAreNotHelpers(condition: String, reaches: Bool) throws {
        let source = """
            import Testing

            struct Pair { var second = 2 }

            @Suite struct PairTests {
                @Test func first() {
                    #expect(\(condition))
                }

                @Test func second() {
                    #expect(Exchange.rate > 0)
                }
            }
            """
        let names = try Self.names(
            of: LinkageFixture.key("first()", suite: "PairTests"),
            files: [SourceFile(path: "Tests/LedgerTests/PairTests.swift", contents: source)]
        )
        #expect(names.contains("second"))
        #expect(names.contains("Exchange") == reaches)
    }

    @Test("The XCTest context: stored properties and setUp are read, other methods are not")
    func xctestContext() throws {
        let source = """
            import XCTest

            final class FeeTests: XCTestCase {
                var ledger: Ledger!

                override func setUp() {
                    ledger = Ledger(fees: FeeSchedule.standard)
                }

                func testCharges() {
                    XCTAssertEqual(ledger.charge(10), 11)
                }

                func testOther() {
                    XCTAssertTrue(Exchange.isOpen)
                }
            }
            """
        let names = try Self.names(
            of: TestKey(module: "LedgerTests", suitePath: ["FeeTests"], name: "testCharges"),
            files: [SourceFile(path: "Tests/LedgerTests/FeeTests.swift", contents: source)]
        )
        #expect(names.isSuperset(of: ["Ledger", "FeeSchedule", "standard", "charge", "XCTestCase"]))
        #expect(!names.contains("Exchange"))
    }
}
