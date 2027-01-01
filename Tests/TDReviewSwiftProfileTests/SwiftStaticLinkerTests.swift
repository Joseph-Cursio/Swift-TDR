import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// WL-1's `[static]` join and its acceptance pieces (E45), with the D19 module filter.
@Suite("Static linkage: referenced names meet changed symbols (WL-1, E45)")
struct SwiftStaticLinkerTests {
    private static let moneyPath = "Sources/Ledger/Money.swift"

    private static let baseMoney = """
        public struct Money {
            public var cents: Int
            public init(cents: Int) { self.cents = cents }
            public func rounded() -> Money {
                Money(cents: cents / 100 * 100)
            }
        }
        """

    private static let headMoney = """
        public struct Money {
            public var cents: Int
            public init(cents: Int) { self.cents = cents }
            public func rounded() -> Money {
                Money(cents: (cents + 50) / 100 * 100)
            }
        }
        """

    private static let ledgerTests = """
        import Testing
        @testable import Ledger

        @Suite struct MoneyTests {
            @Test func rounds() {
                #expect(Money(cents: 150).rounded().cents == 200)
            }

            @Test func keepsCents() {
                #expect(Money(cents: 1).cents == 1)
            }
        }
        """

    private static let otherTests = """
        import Testing
        @testable import Other

        @Suite struct RoundingTests {
            @Test func roundsToo() {
                #expect(Gauge(level: 3).rounded() == 3)
            }
        }
        """

    private static var files: [SourceFile] {
        [
            SourceFile(path: "Tests/LedgerTests/MoneyTests.swift", contents: ledgerTests),
            SourceFile(path: "Tests/OtherTests/RoundingTests.swift", contents: otherTests),
            SourceFile(path: "Sources/Ledger/Money.swift", contents: headMoney),
            SourceFile(path: "Sources/Other/Gauge.swift", contents: "struct Gauge {}"),
        ]
    }

    private static var hunks: [ProductionHunk] {
        LinkageFixture.hunks(path: moneyPath, base: baseMoney, head: headMoney)
    }

    @Test("WL-1: a test referencing a changed function links its hunk [static], on both versions")
    func linksChangedFunction() throws {
        let hunk = try #require(Self.hunks.first)
        let key = LinkageFixture.key("rounds()", suite: "MoneyTests")
        let base = LinkageFixture.side(.base, manifest: LinkageFixture.staticManifest, files: Self.files)
        let head = LinkageFixture.side(.head, manifest: LinkageFixture.staticManifest, files: Self.files)
        let links = SwiftStaticLinker.links(
            base: base.matches(of: key, span: nil, hunks: Self.hunks),
            head: head.matches(of: key, span: nil, hunks: Self.hunks)
        )
        #expect(links == [HunkLink(hunk: hunk.id, via: .static, sides: [.base, .head], symbols: ["rounded"])])
    }

    @Test("WL-1: a test referencing no changed symbol gets no links")
    func noChangedSymbol() {
        let head = LinkageFixture.side(.head, manifest: LinkageFixture.staticManifest, files: Self.files)
        let key = LinkageFixture.key("keepsCents()", suite: "MoneyTests")
        #expect(head.matches(of: key, span: nil, hunks: Self.hunks).isEmpty)
    }

    @Test("A test target that does not reach the hunk's module does not link it (D19)")
    func moduleFilter() throws {
        let head = LinkageFixture.side(.head, manifest: LinkageFixture.staticManifest, files: Self.files)
        let key = LinkageFixture.key("roundsToo()", suite: "RoundingTests", module: "OtherTests")
        #expect(head.matches(of: key, span: nil, hunks: Self.hunks).isEmpty)
        let reach = try #require(head.reach)
        #expect(reach.reach == ["LedgerTests": ["Ledger"], "OtherTests": ["Other"]])
    }

    @Test("Under the convention fallback there is no module reach and no filter")
    func conventionFallback() {
        let head = LinkageFixture.side(.head, manifest: LinkageFixture.dynamicManifest, files: Self.files)
        #expect(head.reach == nil)
        let key = LinkageFixture.key("roundsToo()", suite: "RoundingTests", module: "OtherTests")
        #expect(head.matches(of: key, span: nil, hunks: Self.hunks).values.map { $0.sorted() } == [["rounded"]])
        #expect(SwiftLinkage.disclosures(unfiltered: [.base, .head]) == [
            "[static] links not filtered by production module at base and head: targets mapped by SwiftPM "
                + "convention, so their dependencies are not known (D19, E45)",
        ])
        #expect(SwiftLinkage.disclosures(unfiltered: []).isEmpty)
        #expect(DenyList.violations(in: SwiftLinkage.disclosures(unfiltered: [.head]).joined()).isEmpty)
    }

    @Test("An operator symbol links only when the version also names its container")
    func operatorNeedsContainer() {
        let plus = ChangedSymbol(name: "+", container: "Money", display: "+(lhs:rhs:)", kind: "operator")
        let hunk = ProductionHunk(
            id: HunkID(path: Self.moneyPath, start: 9, end: 9),
            path: Self.moneyPath,
            module: "Ledger",
            change: .modified,
            spans: HunkSpans(preImage: LineSpan(start: 9, end: 9), postImage: LineSpan(start: 9, end: 9)),
            symbols: HunkSymbols(base: [plus], head: [plus])
        )
        #expect(SwiftStaticLinker.matches(names: ["+"], hunks: [hunk], side: .head, reach: nil).isEmpty)
        #expect(SwiftStaticLinker.matches(names: ["+", "Money"], hunks: [hunk], side: .head, reach: nil) == [
            hunk.id: ["+"],
        ])
        #expect(SwiftStaticLinker.matches(names: ["+", "Money"], hunks: [hunk], side: .head, reach: ["Other"]).isEmpty)
    }

    @Test("A changed subscript links a test that subscripts its type, not one that subscripts an Array")
    func subscriptNeedsContainer() throws {
        let base = """
            public struct Money {
                public var cents: Int
                public init(cents: Int) { self.cents = cents }
                public subscript(index: Int) -> Int {
                    cents / 100
                }
            }
            """
        let head = base.replacingOccurrences(of: "cents / 100", with: "cents % 100")
        let tests = """
            import Testing
            @testable import Ledger

            @Suite struct MoneyTests {
                @Test func subscripts() {
                    #expect(Money(cents: 5)[0] == 5)
                }

                @Test func arrays() {
                    let values = [1, 2]
                    #expect(values[0] == 1)
                }
            }
            """
        let changed = LinkageFixture.hunks(path: Self.moneyPath, base: base, head: head)
        let subscriptHunk = try #require(changed.first)
        #expect(subscriptHunk.symbols(.head).map(\.name) == ["subscript"])
        let sources = [
            SourceFile(path: "Tests/LedgerTests/MoneyTests.swift", contents: tests),
            SourceFile(path: Self.moneyPath, contents: head),
        ]
        let side = LinkageFixture.side(.head, manifest: LinkageFixture.staticManifest, files: sources)
        let subscripts = LinkageFixture.key("subscripts()", suite: "MoneyTests")
        let linked = side.matches(of: subscripts, span: nil, hunks: changed)
        #expect(linked == [subscriptHunk.id: ["subscript"]])
        let arrays = LinkageFixture.key("arrays()", suite: "MoneyTests")
        #expect(side.matches(of: arrays, span: nil, hunks: changed).isEmpty)
    }

    @Test("A row unions its versions by class; each link records the sides that made it")
    func rowUnion() {
        #expect(SwiftStaticLinker.sides(of: .unchanged) == [.base, .head])
        #expect(SwiftStaticLinker.sides(of: .supportAffected) == [.base, .head])
        #expect(SwiftStaticLinker.sides(of: .modifiedAssertive) == [.base, .head])
        #expect(SwiftStaticLinker.sides(of: .new) == [.head])
        #expect(SwiftStaticLinker.sides(of: .dropped) == [.base])
        #expect(SwiftStaticLinker.sides(of: .silenced) == [.base])

        let first = HunkID(path: Self.moneyPath, start: 1, end: 2)
        let second = HunkID(path: Self.moneyPath, start: 9, end: 9)
        let links = SwiftStaticLinker.links(base: [first: ["a"], second: ["b"]], head: [first: ["c"]])
        #expect(links == [
            HunkLink(hunk: first, via: .static, sides: [.base, .head], symbols: ["a", "c"]),
            HunkLink(hunk: second, via: .static, sides: [.base], symbols: ["b"]),
        ])
    }
}
