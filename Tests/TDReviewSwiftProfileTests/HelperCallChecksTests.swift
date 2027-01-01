import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E139 (#87): a statement that calls a test-code function holding an assertion is a check, whatever its name.
@Suite("E139: calls of checking helpers count as checks")
struct HelperCallChecksTests {
    private static let path = "Tests/AppTests/PriceTests.swift"
    private static let helper = "func priceIs(_ actual: Int, _ expected: Int) { #expect(actual == expected) }"

    /// One test with `body`; `helpers` at file scope, so that no suite owns them and E106 folds none.
    struct Version: Sendable {
        var body: String
        var helpers = HelperCallChecksTests.helper

        var source: String {
            "import Testing\n\(helpers)\nstruct S {\n@Test func price() throws { \(body) }\n}\n"
        }
    }

    private static func row(_ base: Version, _ head: Version) throws -> ClassifiedRow {
        let result = RevisionPairFixture.classifyFile(path, base: base.source, head: head.source)
        return try RevisionPairFixture.row("AppTests.S/price()", in: result)
    }

    @Test("A check that goes, changes or gives way to a trivial one doesn't read as harmless", arguments: [
        ("priceIs(f(1), x); priceIs(f(2), x)", "priceIs(f(1), x)", AssertionDirection.looser),
        ("priceIs(f(1), x)", "#expect(Bool(true))", .unknown),
        ("priceIs(f(a), x)", "priceIs(g(a), x)", .unknown),
        ("self.priceIs(f(a), x)", "", .looser),
        ("try priceIs(f(a), x)", "let done = true", .looser),
        ("priceIs(f(a), x)", "if ready { priceIs(f(a), x) }", .unknown),
    ])
    func weaker(base: String, head: String, direction: AssertionDirection) throws {
        let row = try Self.row(Version(body: base), Version(body: head))
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.direction == direction)
    }

    @Test("What is no change of the check reads as before", arguments: [
        ("let a = f(1); priceIs(a, x)", "let b = f(1); priceIs(b, x)", ChangeClass.modifiedStructural),
        ("priceIs(f(1), x)", "priceIs(f(1), x); log()", .modifiedStructural),
        ("priceIs(f(a), x)", "priceIs(f(a), x); priceIs(g(a), x)", .modifiedStructural),
        ("priceIs(f(a), x)", "priceIs(f(a), x); priceIs(g(2), x)", .modifiedInput),
        ("let y = try load(a)", "let y = try load(b)", .modifiedStructural),
        ("other.priceIs(f(a), x)", "other.priceIs(g(a), x)", .modifiedStructural),
        ("func priceIs(_ n: Int) {}; priceIs(a)", "func priceIs(_ n: Int) {}; priceIs(b)", .modifiedStructural),
    ])
    func noChange(base: String, head: String, changeClass: ChangeClass) throws {
        let helpers = Self.helper + "\nfunc load(_ n: Int) throws -> Int { try #require(n as Int?) }"
        let row = try Self.row(Version(body: base, helpers: helpers), Version(body: head, helpers: helpers))
        #expect(row.changeClass == changeClass)
    }

    @Test("An added call doesn't make another edit beside it read as tightened")
    func addedBesideAnInput() throws {
        let row = try Self.row(
            Version(body: "#expect(f(2) == y)"), Version(body: "#expect(f(3) == y); priceIs(f(a), x)")
        )
        #expect(row.direction != .stricter)
    }

    @Test("A check moved into a new function: unknown, and the row names the function and its file", arguments: [
        "priceIs", "checkPrice",
    ])
    func movedIntoNewFunction(name: String) throws {
        let row = try Self.row(
            Version(body: "#expect(f(1) == 150)", helpers: ""),
            Version(body: "\(name)(f(1), 150)", helpers: Self.helper.replacingOccurrences(of: "priceIs", with: name))
        )
        #expect(row.direction == .unknown)
        #expect(row.checksMovedInto == ["\(name) (PriceTests.swift)"])
    }

    /// The call after the return is the last check at both revisions, and the one before it is only skipped at head.
    @Test("An early return that moves in front of a check, with a helper's call after both")
    func earlyReturn() throws {
        let (check, exit, call) = ("#expect(f(1) == x)", "if slow { return }", "priceIs(f(2), x)")
        func direction(_ base: [String], _ head: [String]) throws -> String {
            let row = try Self.row(
                Version(body: base.joined(separator: "; ")), Version(body: head.joined(separator: "; "))
            )
            return (row.direction?.rawValue ?? row.changeClass.rawValue) + ": " + row.reasons.joined(separator: ", ")
        }
        let skipped = try direction([check, exit, call], [exit, check, call])
        #expect(skipped == "looser: new early return")
        let skippedCall = try direction([check, call], [check, exit, call])
        #expect(skippedCall == "looser: new early return")
        let removed = try direction([exit, check, call], [check, call])
        #expect(removed == "stricter: early return removed")
        // Beside another input, a return that only the call came after doesn't read as tightening.
        let besideAnInput = try direction(["load(50)", check, exit, call], ["load(1)", check, call])
        #expect(besideAnInput == "modified-input: literal input changed")
    }

    @Test("A check moved into a function that was renamed too: the row has its new name")
    func movedIntoRenamedFunction() throws {
        let row = try Self.row(
            Version(body: "#expect(f(1) == 150); priceIs(f(2), x)"),
            Version(
                body: "costs(f(1), 150); costs(f(2), x)",
                helpers: Self.helper.replacingOccurrences(of: "priceIs", with: "costs")
            )
        )
        #expect(row.reasons == ["opaque assertion changed: #expect → costs"])
        #expect(row.checksMovedInto == ["costs (PriceTests.swift)"])
    }

    @Test("A function that only got another name is the same check; one that checks less is not")
    func renamed() throws {
        let calls = ("priceIs(f(a), x)", "costs(f(a), x)")
        let renamed = Self.helper.replacingOccurrences(of: "priceIs", with: "costs")
        let same = try Self.row(Version(body: calls.0), Version(body: calls.1, helpers: renamed))
        #expect(same.changeClass == .modifiedStructural)
        let looser = renamed.replacingOccurrences(of: "==", with: ">=")
        #expect(try Self.row(Version(body: calls.0), Version(body: calls.1, helpers: looser)).direction == .unknown)
    }

    @Test("Beside a helper that the suite's tests fold (E106), another one's calls count too")
    func besideFoldedHelper() throws {
        func source(_ body: String) -> String {
            """
            import Testing
            \(Self.helper)
            struct S {
                @Test func price() { \(body) }
                func check(_ n: Int) { #expect(n == 3) }
            }
            """
        }
        let result = RevisionPairFixture.classifyFile(
            Self.path, base: source("check(a); priceIs(f(a), x)"), head: source("check(a)")
        )
        let row = try RevisionPairFixture.row("AppTests.S/price()", in: result)
        #expect(row.direction == .looser)
        #expect(row.flags.contains(.foldedHelper))
    }

    @Test("An edit of the function itself stays test support (D9), and so does the function")
    func editedFunction() throws {
        let looser = Self.helper.replacingOccurrences(of: "==", with: ">=")
        let row = try Self.row(Version(body: "priceIs(f(a), x)"), Version(body: "priceIs(f(a), x)", helpers: looser))
        #expect(row.changeClass == .supportAffected)
        #expect(row.flags.isEmpty)
    }
}
