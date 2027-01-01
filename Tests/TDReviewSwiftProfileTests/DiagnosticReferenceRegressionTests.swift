import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E97 (X3, E46): the compiler's diagnostics refer to declarations, not to every quoted word. A
/// review of E97 found the quoted type of a member lookup naming the hunk that inserts a member
/// into that type (an insertion is named by its type, E44), the types of a failed conversion and
/// argument labels naming unrelated hunks, and an apostrophe in the test file's path, which E97
/// prefixes to each detail, pairing with the message's quotes so that nothing was read.
@Suite("Diagnostic references: a member by its type; types in context, labels and paths name nothing (E97)")
struct DiagnosticReferenceRegressionTests {
    private static let testFile = "Tests/ShopTests/LegacyTests.swift"

    /// Base `Price` has a long `discounted` and `legacyTotal`; head deletes `legacyTotal` and
    /// inserts `euros` at the top, so one hunk is the insertion (named `Price`, a type) and one
    /// the removal.
    private static let basePrice = """
        public enum Price {
            public static func discounted(_ cents: Int, percent: Int) -> Int {
                let a = cents
                let b = percent
                let c = a * b
                let d = c / 100
                let e = a - d
                let f = e
                let g = f
                let h = g
                return h
            }

            public static func legacyTotal(_ items: [Int]) -> Int {
                items.reduce(0, +)
            }
        }
        """

    private static let headPrice = """
        public enum Price {
            public static func euros(_ cents: Int) -> Int {
                (cents + 50) / 100
            }

            public static func discounted(_ cents: Int, percent: Int) -> Int {
                let a = cents
                let b = percent
                let c = a * b
                let d = c / 100
                let e = a - d
                let f = e
                let g = f
                let h = g
                return h
            }
        }
        """

    private static let key = TestKey(module: "ShopTests", suitePath: [], name: "legacyTotal()")

    /// A repaired file's DNC(unit) issue as `SwiftMatrixPipeline.repairCells` writes it (E97).
    private static func repairIssue(_ messages: [String], file: String = testFile) -> IssueEvidence {
        IssueEvidence(
            location: IssueLocation(path: file, line: 5),
            message: "the test did not compile in this workspace and was left out (EX-4)",
            details: messages.enumerated().map { "\(file):\(5 + $0.offset): \($0.element)" }
        )
    }

    private static func hunk(start: Int, symbols: [ChangedSymbol]) -> ProductionHunk {
        ProductionHunk(
            id: HunkID(path: "Sources/Shop/Shop.swift", start: start, end: start + 2),
            path: "Sources/Shop/Shop.swift",
            module: "Shop",
            change: .modified,
            spans: HunkSpans(
                preImage: LineSpan(start: start, end: start + 2),
                postImage: LineSpan(start: start, end: start + 2)
            ),
            symbols: HunkSymbols(base: symbols, head: symbols)
        )
    }

    private static func member(_ name: String, of container: String, kind: String = "function") -> ChangedSymbol {
        ChangedSymbol(name: name, container: container, display: "\(name)()", kind: kind)
    }

    private static func named(_ issue: IssueEvidence, _ hunks: [ProductionHunk]) -> [HunkID] {
        let input = SwiftDiagnosticInput(row: RowIdentity(key: key), issues: [issue])
        let result = SwiftLinkage.diagnosticHunks([input], hunks: hunks)
        return result.first?.hunks ?? []
    }

    @Test("A missing member names the hunk that removed it, not the hunk that inserted another member")
    func memberLookupTypeIsNotAReference() throws {
        let hunks = LinkageFixture.hunks(
            path: "Sources/Shop/Price.swift", base: Self.basePrice, head: Self.headPrice, module: "Shop"
        )
        let insertion = try #require(hunks.first { $0.baseSymbols.map(\.name) == ["Price"] })
        let removal = try #require(hunks.first { $0.baseSymbols.contains { $0.name == "legacyTotal" } })
        #expect(insertion.id != removal.id)
        let issue = Self.repairIssue(["type 'Price' has no member 'legacyTotal'"])
        #expect(SwiftDiagnosticNames.references(in: [issue])
            == [SwiftDiagnosticReference(name: "legacyTotal", container: "Price")])
        #expect(Self.named(issue, hunks) == [removal.id])
    }

    @Test("A member reference matches that type's member only")
    func memberNeedsItsType() {
        let money = Self.hunk(start: 10, symbols: [Self.member("rounded", of: "Money")])
        let price = Self.hunk(start: 40, symbols: [Self.member("rounded", of: "Price")])
        let issue = Self.repairIssue(["value of type 'Ledger.Money' has no member 'rounded'"])
        #expect(Self.named(issue, [money, price]) == [money.id])
        let initializer = Self.hunk(start: 60, symbols: [Self.member("Money", of: "Money", kind: "initializer")])
        #expect(Self.named(Self.repairIssue(["type 'Money' has no member 'init'"]), [money, initializer])
            == [initializer.id])
    }

    @Test("Conversion types, argument labels, keywords and a member without its type name no hunk")
    func contextNamesNothing() {
        let hunks = [
            Self.hunk(start: 10, symbols: [
                ChangedSymbol(name: "Money", container: nil, display: "Money", kind: "type"),
            ]),
            Self.hunk(start: 20, symbols: [Self.member("rate", of: "Price", kind: "property")]),
            Self.hunk(start: 30, symbols: [Self.member("currency", of: "Money", kind: "property")]),
            Self.hunk(start: 40, symbols: [Self.member("append", of: "Basket")]),
        ]
        let issue = Self.repairIssue([
            "cannot convert value of type 'Int' to expected argument type 'Money'",
            "extra argument 'rate' in call",
            "missing argument for parameter 'currency' in call",
            "no exact matches in call to instance method 'append'",
            "'let' declarations cannot be computed properties",
        ])
        #expect(SwiftDiagnosticNames.references(in: [issue]).isEmpty)
        #expect(Self.named(issue, hunks).isEmpty)
        let missingType = Self.repairIssue(["cannot find type 'Money' in scope"])
        #expect(Self.named(missingType, hunks) == [hunks[0].id])
    }

    @Test("An apostrophe in the test file's path does not shift the message's quotes")
    func apostropheInPath() {
        let file = "Tests/Joe's Tests/LegacyTests.swift"
        let issue = Self.repairIssue(["type 'Price' has no member 'legacyTotal'"], file: file)
        #expect(SwiftDiagnosticNames.references(in: [issue])
            == [SwiftDiagnosticReference(name: "legacyTotal", container: "Price")])
        #expect(SwiftDiagnosticNames.message(of: "\(file):12: cannot find 'x' in scope", at: issue.location)
            == "cannot find 'x' in scope")
        #expect(SwiftDiagnosticNames.message(of: "[#ArgumentLabels]", at: issue.location) == "[#ArgumentLabels]")
        #expect(SwiftDiagnosticNames.message(of: "\(file):x: y", at: issue.location) == "\(file):x: y")
    }
}
