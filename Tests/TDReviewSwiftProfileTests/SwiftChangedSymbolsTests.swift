import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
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

    @Test("A code line between members maps to the type")
    func betweenMembers() throws {
        let hunk = try Self.onlyHunk(Self.replacing(line: 9, with: "    #warning(\"dollars\")"))
        #expect(hunk.headSymbols == [ChangedSymbol(name: "Money", container: nil, display: "Money", kind: "type")])
        // E87: the blank line it replaces maps nothing, so the base side maps through the run's
        // insertion point, as a pure insertion would.
        #expect(hunk.baseSymbols == hunk.headSymbols)
    }

    @Test("E87: a comment or blank line between members maps to no symbol")
    func commentBetweenMembers() throws {
        let hunk = try Self.onlyHunk(Self.replacing(line: 9, with: "    // Dollars, rounded down."))
        #expect(hunk.headSymbols.isEmpty)
        #expect(hunk.baseSymbols.isEmpty)
    }

    @Test("E87: an added doc comment above a member maps to nothing on either side (swift-argument-parser #933)")
    func docCommentInsertion() throws {
        var lines = LineDiff.lines(of: Self.money)
        lines.insert(contentsOf: ["    /// The amount, in cents.", "    ///", "    /// Never negative."], at: 5)
        let hunk = try Self.onlyHunk(lines.joined(separator: "\n"))
        #expect(hunk.preImage == nil)
        #expect(hunk.baseSymbols.isEmpty)
        #expect(hunk.headSymbols.isEmpty)

        let edited = Self.money.replacingOccurrences(of: "// Money in cents.", with: "/// Money, in cents.")
        let typeDoc = try Self.onlyHunk(edited)
        #expect(typeDoc.baseSymbols.isEmpty)
        #expect(typeDoc.headSymbols.isEmpty)
    }

    @Test("E87: a doc line joined to a body change maps only to the member (swift-service-lifecycle #250)")
    func docCommentWithBodyChange() throws {
        var lines = LineDiff.lines(of: Self.money)
        lines[6] = "        self.cents = max(0, cents)"
        lines.insert("    /// Clamps to zero.", at: 5)
        let hunk = try Self.onlyHunk(lines.joined(separator: "\n"))
        #expect(hunk.baseSymbols == [Self.initializer])
        #expect(hunk.headSymbols == [Self.initializer])
    }

    @Test("E87: a comment-looking line inside a multi-line string literal is code")
    func stringLiteralLinesAreCode() {
        let source = "let text = \"\"\"\n    // not a comment\n\n    \"\"\"\nlet other = 1\n"
        let index = SwiftDeclarationIndex(source: source)
        #expect(!index.isTriviaOnly(2))
        #expect(!index.isTriviaOnly(3))
        #expect(!index.isTriviaOnly(5))
        #expect(SwiftDeclarationIndex(source: "// a\n\nlet x = 1 // b\n").codeLines == [3])
    }

    private static let initializer = ChangedSymbol(
        name: "Money", container: "Money", display: "init(cents:)", kind: "initializer"
    )

    /// `source` with each block of lines placed before its 1-based line of `source`.
    private static func inserting(_ blocks: [Int: [String]], into source: String = money) -> String {
        var lines = LineDiff.lines(of: source)
        for line in blocks.keys.sorted(by: >) {
            lines.insert(contentsOf: blocks[line] ?? [], at: line - 1)
        }
        return lines.joined(separator: "\n")
    }

    @Test("E87: /* and */ lines added around code, or removed from it, keep the code's symbol on both sides")
    func blockCommentDelimiters() throws {
        let commentedOut = Self.inserting([7: ["        /*"], 8: ["        */"]])
        let hunk = try Self.onlyHunk(commentedOut)
        #expect(hunk.baseSymbols == [Self.initializer])
        #expect(hunk.headSymbols == [Self.initializer])

        let uncommented = LinkageFixture.hunks(path: Self.path, base: commentedOut, head: Self.money)
        #expect(uncommented.map(\.baseSymbols) == [[Self.initializer]])
        #expect(uncommented.map(\.headSymbols) == [[Self.initializer]])
    }

    @Test("E87: delimiters far apart give two hunks, and both carry the commented-out code's symbol")
    func farBlockCommentDelimiters() {
        let body = (1...10).map { "    total += \($0)" }
        let base = (["func sum() -> Int {", "    var total = 0"] + body + ["    return total", "}"])
            .joined(separator: "\n")
        let head = Self.inserting([3: ["    /*"], 13: ["    */"]], into: base)
        let hunks = LinkageFixture.hunks(path: Self.path, base: base, head: head)
        let sum = ["sum"]
        #expect(hunks.count == 2)
        #expect(hunks.map { $0.baseSymbols.map(\.name) } == [sum, sum])
        #expect(hunks.map { $0.headSymbols.map(\.name) } == [sum, sum])
    }

    @Test("E87: uncommenting a member by deleting its /* and */ lines maps the member it adds")
    func uncommentedMember() {
        let base = Self.inserting([20: ["    /*"], 23: ["    */"]])
        let hunks = LinkageFixture.hunks(path: Self.path, base: base, head: Self.money)
        #expect(hunks.count == 1)
        #expect(hunks.first?.headSymbols.map(\.name) == ["rounded"])
        #expect(hunks.first?.baseSymbols.isEmpty == false)
    }

    @Test("E87: code replaced by a comment, or a comment by code, maps on both sides like a deletion or insertion")
    func codeReplacedByComment() throws {
        let commented = Self.replacing(line: 7, with: "        // self.cents = cents")
        let hunk = try Self.onlyHunk(commented)
        #expect(hunk.baseSymbols == [Self.initializer])
        #expect(hunk.headSymbols == [Self.initializer])

        let restored = LinkageFixture.hunks(path: Self.path, base: commented, head: Self.money)
        #expect(restored.map(\.baseSymbols) == [[Self.initializer]])
        #expect(restored.map(\.headSymbols) == [[Self.initializer]])
    }

    @Test("E87: a block comment's own lines, edited or added whole, map to nothing")
    func blockCommentEdits() throws {
        let note = Self.inserting([9: ["    /*", "     Old note.", "     */"]])
        let edited = note.replacingOccurrences(of: "Old note.", with: "New note.")
        let interior = LinkageFixture.hunks(path: Self.path, base: note, head: edited)
        #expect(interior.count == 1)
        #expect(interior.allSatisfy { $0.baseSymbols.isEmpty && $0.headSymbols.isEmpty })

        let docBlock = try Self.onlyHunk(Self.inserting([6: ["    /**", "     The amount.", "     */"]]))
        #expect(docBlock.baseSymbols.isEmpty)
        #expect(docBlock.headSymbols.isEmpty)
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
        // E87: the inserted blank line maps to nothing; the code line inserted with it still
        // makes the base side's insertion point count.
        #expect(between.headSymbols.map(\.name) == ["halved"])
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
