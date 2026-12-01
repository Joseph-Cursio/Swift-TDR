import RevidCore
@testable import RevidSwiftProfile
import Testing

/// §11.1 `changed_symbols` (CL-7, E44): the innermost declarations around changed lines.
@Suite("Changed symbols: production hunks and the declarations they sit in (CL-7, E44)")
struct SwiftChangedSymbolsTests {
    private static let path = "Sources/Ledger/Money.swift"

    private static let money = """
        import Foundation
        // Money in cents.
        public struct Money {
            var cents: Int

            init(cents: Int) {
                self.cents = cents
            }

            var dollars: Int {
                get { cents / 100 }
            }

            static func + (lhs: Money, rhs: Money) -> Money {
                Money(cents: lhs.cents + rhs.cents)
            }
        }

        extension Money {
            func rounded(to step: Int) -> Money {
                Money(cents: cents / step * step)
            }
        }
        """

    /// `money` with line `number` (1-based) replaced by `text`.
    private static func replacing(line number: Int, with text: String) -> String {
        var lines = LineDiff.lines(of: money)
        lines[number - 1] = text
        return lines.joined(separator: "\n")
    }

    private static func onlyHunk(_ head: String) throws -> ProductionHunk {
        let hunks = LinkageFixture.hunks(path: path, base: money, head: head)
        #expect(hunks.count == 1)
        return try #require(hunks.first)
    }

    @Test("A line in an initializer maps to the initializer, named by its type")
    func initializerNamedByType() throws {
        let hunk = try Self.onlyHunk(Self.replacing(line: 7, with: "        self.cents = max(0, cents)"))
        let expected = ChangedSymbol(name: "Money", container: "Money", display: "init(cents:)", kind: "initializer")
        #expect(hunk.baseSymbols == [expected])
        #expect(hunk.headSymbols == [expected])
        #expect(hunk.id == HunkID(path: Self.path, start: 7, end: 7))
        #expect(hunk.module == "Ledger")
    }

    @Test("A line in an accessor maps to its property")
    func accessorMapsToProperty() throws {
        let hunk = try Self.onlyHunk(Self.replacing(line: 11, with: "        get { cents / 100 + 0 }"))
        let dollars = ChangedSymbol(name: "dollars", container: "Money", display: "dollars", kind: "property")
        #expect(hunk.headSymbols == [dollars])
    }

    @Test("An extension member's container is the extended type")
    func extensionMember() throws {
        let rounding = "        Money(cents: (cents + step / 2) / step * step)"
        let hunk = try Self.onlyHunk(Self.replacing(line: 21, with: rounding))
        #expect(hunk.headSymbols == [
            ChangedSymbol(name: "rounded", container: "Money", display: "rounded(to:)", kind: "function"),
        ])
    }

    @Test("An operator function is an operator symbol with its type as container")
    func operatorSymbol() throws {
        let hunk = try Self.onlyHunk(Self.replacing(line: 15, with: "        Money(cents: rhs.cents + lhs.cents)"))
        let plus = ChangedSymbol(name: "+", container: "Money", display: "+(lhs:rhs:)", kind: "operator")
        #expect(hunk.headSymbols == [plus])
    }

    @Test("A line between members maps to the type")
    func betweenMembers() throws {
        let hunk = try Self.onlyHunk(Self.replacing(line: 9, with: "    // Dollars, rounded down."))
        #expect(hunk.headSymbols == [ChangedSymbol(name: "Money", container: nil, display: "Money", kind: "type")])
        #expect(hunk.baseSymbols == hunk.headSymbols)
    }

    @Test("A file-scope line maps to no symbol")
    func fileScope() throws {
        let hunk = try Self.onlyHunk(Self.replacing(line: 2, with: "// Money, in cents."))
        #expect(hunk.baseSymbols.isEmpty)
        #expect(hunk.headSymbols.isEmpty)
    }

    @Test("A pure insertion maps through its insertion point on the base side")
    func pureInsertion() throws {
        var lines = LineDiff.lines(of: Self.money)
        lines.insert("        precondition(step > 0)", at: 20)
        let inside = try Self.onlyHunk(lines.joined(separator: "\n"))
        let rounded = ChangedSymbol(name: "rounded", container: "Money", display: "rounded(to:)", kind: "function")
        #expect(inside.preImage == nil)
        #expect(inside.baseSymbols == [rounded])
        #expect(inside.headSymbols == [rounded])

        var after = LineDiff.lines(of: Self.money)
        after.insert(contentsOf: ["", "    func halved() -> Money { Money(cents: cents / 2) }"], at: 22)
        let between = try Self.onlyHunk(after.joined(separator: "\n"))
        #expect(between.baseSymbols == [ChangedSymbol(name: "Money", container: nil, display: "Money", kind: "type")])
        #expect(between.headSymbols.map(\.name) == ["Money", "halved"])
    }

    @Test("An added file has no base side; a deleted file has no head side")
    func addedAndDeleted() throws {
        let fees = "struct Fee {\n    var cents: Int\n}\n"
        let added = try #require(LinkageFixture.hunks(path: "Sources/Ledger/Fee.swift", base: nil, head: fees).first)
        #expect(added.change == .added)
        #expect(added.id == HunkID(path: "Sources/Ledger/Fee.swift", start: 1, end: 3))
        #expect(added.preImage == nil)
        #expect(added.baseSymbols.isEmpty)
        #expect(added.headSymbols.map(\.name) == ["Fee", "cents"])

        let deleted = try #require(LinkageFixture.hunks(path: "Sources/Ledger/Fee.swift", base: fees, head: nil).first)
        #expect(deleted.change == .deleted)
        #expect(deleted.id == HunkID(path: "Sources/Ledger/Fee.swift", start: 1, end: 3, removed: true))
        #expect(deleted.postImage == nil)
        #expect(deleted.headSymbols.isEmpty)
        #expect(deleted.baseSymbols.map(\.name) == ["Fee", "cents"])
    }

    @Test("A file that is not Swift gives hunks with no symbols")
    func notSwift() {
        let rates = "Sources/Ledger/rates.json"
        let hunks = LinkageFixture.hunks(path: rates, base: "{\"usd\": 1}\n", head: "{\"usd\": 2}\n")
        #expect(hunks.count == 1)
        #expect(hunks.allSatisfy { $0.baseSymbols.isEmpty && $0.headSymbols.isEmpty })
    }

    @Test("Production modules come from the static layout, or Sources/<Target> by convention")
    func modules() {
        let paths = ["Sources/Ledger/Money.swift", "Sources/TestKit/Builders.swift", "Tests/LedgerTests/T.swift"]
        let layout = LinkageFixture.package(manifest: LinkageFixture.staticManifest, paths: paths).layout
        #expect(SwiftProductionDiff.module(of: "Sources/Ledger/Money.swift", layout: layout) == "Ledger")
        #expect(SwiftProductionDiff.module(of: "Sources/TestKit/Builders.swift", layout: layout) == nil)
        #expect(SwiftProductionDiff.module(of: "Sources/Ledger/Money.swift", layout: .conventional) == "Ledger")
        #expect(SwiftProductionDiff.module(of: "Sources/main.swift", layout: .conventional) == nil)
    }
}
