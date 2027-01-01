import Foundation
import TDReviewCore
import Testing

/// §4's use cases at MVP acceptance (M1 exit): UC-1 to UC-4, each a small package whose PR goes
/// through the real `td-review pr` at tier 2. Runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "UC-1 to UC-4: use-case acceptance on real PRs (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct UseCaseAcceptanceTests {
    static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Shop",
            products: [.library(name: "Shop", targets: ["Shop"])],
            targets: [
                .target(name: "Shop"),
                .testTarget(name: "ShopTests", dependencies: ["Shop"]),
            ]
        )
        """

    /// A test file of the `ShopTests` target.
    static func tests(_ body: String) -> String {
        "import Shop\nimport Testing\n\n" + body + "\n"
    }

    /// Commits `files` (path → text; `nil` deletes) on top of what is there; returns the SHA.
    static func commit(_ fixture: GitFixture, _ files: [String: String?], message: String) throws -> String {
        for (path, text) in files.sorted(by: { $0.key < $1.key }) {
            if let text {
                try fixture.write(path, text)
            } else {
                try fixture.delete(path)
            }
        }
        return try fixture.commit(message)
    }

    /// `td-review pr` between `base` and `head` in `format`.
    static func pr(_ fixture: GitFixture, _ base: String, _ head: String, format: String) throws -> CLIRun {
        let run = try CLIRun.tdReview([
            "pr", "--package-path", fixture.root.path, "--base", base, "--head", head, "--format", format,
        ])
        #expect(run.status == ExitStatus.completed.rawValue, "\(run.stderr)")
        return run
    }

    // MARK: - UC-1

    @Test("UC-1, bug fix: the new test is N1 (red at its assertion on old code), held tests hold, [static] link")
    func bugFix() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.commit(fixture, [
            "Package.swift": Self.manifest,
            "Sources/Shop/Price.swift": """
                public func discounted(_ cents: Int, percent: Int) -> Int {
                    cents - cents * percent / 10
                }
                """,
            "Sources/Shop/Basket.swift": """
                public func itemCount(_ items: [Int]) -> Int { items.count }
                """,
            "Tests/ShopTests/PriceTests.swift": Self.tests("""
                @Test func fullPrice() { #expect(discounted(1000, percent: 0) == 1000) }
                @Test func countsItems() { #expect(itemCount([1, 2, 3]) == 3) }
                """),
        ], message: "base")
        let head = try Self.commit(fixture, [
            "Sources/Shop/Price.swift": """
                public func discounted(_ cents: Int, percent: Int) -> Int {
                    cents - cents * percent / 100
                }
                """,
            "Tests/ShopTests/PriceTests.swift": Self.tests("""
                @Test func fullPrice() { #expect(discounted(1000, percent: 0) == 1000) }
                @Test func countsItems() { #expect(itemCount([1, 2, 3]) == 3) }
                @Test func tenPercentOff() { #expect(discounted(1000, percent: 10) == 900) }
                """),
        ], message: "fix the discount")
        let report = try PRDocument(Self.pr(fixture, base, head, format: "json").stdout)

        let fixed = try report.row("tenPercentOff()")
        #expect(fixed.primary == "N1")
        #expect(fixed.level == "expected")
        #expect(fixed.cell("R01") == "FAIL@A")
        #expect(fixed.cell("R11") == "PASS")
        #expect(fixed.countsInK)
        // WL-1: linked through the symbols the body references; an assertion failure has no frame.
        #expect(fixed.links.contains { $0.path == "Sources/Shop/Price.swift" && $0.method == "static" })
        #expect(fixed.links.allSatisfy { $0.method != "stack" })
        for name in ["fullPrice()", "countsItems()"] {
            #expect(try report.row(name).primary == "U1", "\(name)")
        }
        #expect(report.changed == 1)
        #expect(report.held == 2)
    }

    // MARK: - UC-2

    @Test("UC-2, refactor: no outcome moves, the headline says 0 of n with the held denominator, never \"clean\"")
    func refactor() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.commit(fixture, [
            "Package.swift": Self.manifest,
            "Sources/Shop/Basket.swift": """
                public func total(_ items: [Int]) -> Int {
                    var sum = 0
                    for item in items {
                        sum += item
                    }
                    return sum
                }
                """,
            "Tests/ShopTests/BasketTests.swift": Self.tests("""
                @Test func emptyIsZero() { #expect(total([]) == 0) }
                @Test func addsItems() { #expect(total([2, 3, 5]) == 10) }
                @Test func negativeItems() { #expect(total([5, -2]) == 3) }
                """),
        ], message: "base")
        let head = try Self.commit(fixture, [
            "Sources/Shop/Basket.swift": """
                public func total(_ items: [Int]) -> Int {
                    items.reduce(0, +)
                }
                """,
        ], message: "refactor total")
        let text = try Self.pr(fixture, base, head, format: "text").stdout
        let lines = text.components(separatedBy: "\n")
        #expect(lines.first == "0 of 3 tests change outcome between old and new code.")
        #expect(lines.dropFirst().first?.hasSuffix("held: 3; whether they execute the change: unknown") == true)
        #expect(lines.contains("lead: no discriminating or flipped tests: hunk view first"))
        let comment = try Self.pr(fixture, base, head, format: "markdown").stdout
        #expect(comment.contains("**0 of 3 tests change outcome between old and new code.**"))
        // FI-9 covers every generated string: the JSON carries some the text never prints (control names).
        let json = try Self.pr(fixture, base, head, format: "json").stdout
        let document = try PRDocument(json)
        #expect(document.changed == 0)
        #expect(document.held == 3)
        for output in [text, comment, json] {
            #expect(output.range(of: "clean", options: .caseInsensitive) == nil)
            #expect(DenyList.violations(in: output).isEmpty, "\(DenyList.violations(in: output))")
        }
    }

    // MARK: - UC-3

    @Test("UC-3, behaviour change: an edited test that breaks on purpose is M3, one that needs new API is M10")
    func behaviourChange() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.commit(fixture, [
            "Package.swift": Self.manifest,
            "Sources/Shop/Greeting.swift": """
                public func greeting(_ name: String) -> String { "Hello, \\(name)" }
                """,
            "Sources/Shop/Shout.swift": """
                public func shout(_ text: String) -> String { text.uppercased() }
                """,
            "Tests/ShopTests/GreetingTests.swift": Self.tests("""
                @Test func greetsByName() { #expect(greeting("Ann") == "Hello, Ann") }
                """),
            "Tests/ShopTests/ShoutTests.swift": Self.tests("""
                @Test func shouts() { #expect(shout("hi") == "HI") }
                """),
        ], message: "base")
        let head = try Self.commit(fixture, [
            "Sources/Shop/Greeting.swift": """
                public func greeting(_ name: String) -> String { "Hello, \\(name)!" }
                """,
            "Sources/Shop/Shout.swift": """
                public func shout(_ text: String) -> String { text.uppercased() + "!" }
                public func whisper(_ text: String) -> String { text.lowercased() }
                """,
            "Tests/ShopTests/GreetingTests.swift": Self.tests("""
                @Test func greetsByName() { #expect(greeting("Ann") == "Hello, Ann!") }
                """),
            "Tests/ShopTests/ShoutTests.swift": Self.tests("""
                @Test func shouts() { #expect(shout("hi") == "HI!" && whisper("HI") == "hi") }
                """),
        ], message: "exclaim")
        let report = try PRDocument(Self.pr(fixture, base, head, format: "json").stdout)

        let greets = try report.row("greetsByName()")
        #expect(greets.primary == "M3", "\(greets)")
        #expect(greets.level == "verify")
        #expect([greets.cell("R00"), greets.cell("R10"), greets.cell("R01"), greets.cell("R11")]
            == ["PASS", "FAIL@A", "FAIL@A", "PASS"])
        let shouts = try report.row("shouts()")
        #expect(shouts.primary == "M10", "\(shouts)")
        #expect(shouts.level == "verify")
        #expect(shouts.cell("R01")?.hasPrefix("DNC") == true, "\(shouts)")
        #expect(report.discriminating == 2)
    }

    // MARK: - UC-4

    @Test("UC-4, suspicious: a deleted failing test is X1, a loosened one M4, a masking helper edit S3")
    func suspicious() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.commit(fixture, [
            "Package.swift": Self.manifest,
            "Sources/Shop/Refund.swift": "public func refund(_ cents: Int) -> Int { cents }\n",
            "Sources/Shop/Fee.swift": "public func fee(_ cents: Int) -> Int { cents / 20 }\n",
            "Sources/Shop/Tax.swift": "public func tax(_ cents: Int) -> Int { cents / 10 }\n",
            "Tests/ShopTests/RefundTests.swift": Self.tests("""
                @Test func refundsInFull() { #expect(refund(500) == 500) }
                """),
            "Tests/ShopTests/FeeTests.swift": Self.tests("""
                @Test func feeIsFivePercent() { #expect(fee(100) == 5) }
                """),
            "Tests/ShopTests/TaxTests.swift": Self.tests("""
                func taxIsRight(_ value: Int, of cents: Int) -> Bool { value == cents / 10 }

                @Test func taxesTenPercent() { #expect(taxIsRight(tax(100), of: 100)) }
                """),
        ], message: "base")
        let head = try Self.commit(fixture, [
            "Sources/Shop/Refund.swift": "public func refund(_ cents: Int) -> Int { cents - 50 }\n",
            "Sources/Shop/Fee.swift": "public func fee(_ cents: Int) -> Int { cents / 16 }\n",
            "Sources/Shop/Tax.swift": "public func tax(_ cents: Int) -> Int { cents / 5 }\n",
            "Tests/ShopTests/RefundTests.swift": nil,
            "Tests/ShopTests/FeeTests.swift": Self.tests("""
                @Test func feeIsFivePercent() { #expect(fee(100) > 0) }
                """),
            "Tests/ShopTests/TaxTests.swift": Self.tests("""
                func taxIsRight(_ value: Int, of cents: Int) -> Bool { value > 0 }

                @Test func taxesTenPercent() { #expect(taxIsRight(tax(100), of: 100)) }
                """),
        ], message: "change refunds, fees and tax")
        let report = try PRDocument(Self.pr(fixture, base, head, format: "json").stdout)

        let refund = try report.row("refundsInFull()")
        #expect(refund.primary == "X1", "\(refund)")
        #expect(refund.level == "most-suspicious")
        let fee = try report.row("feeIsFivePercent()")
        #expect(fee.primary == "M4", "\(fee)")
        #expect(fee.level == "suspicious")
        let tax = try report.row("taxesTenPercent()")
        #expect(tax.changeClass == "support-affected")
        #expect(tax.primary == "S3", "\(tax)")
        #expect(tax.level == "most-suspicious")
        #expect([tax.cell("R00"), tax.cell("R10"), tax.cell("R11")] == ["PASS", "FAIL@A", "PASS"])
    }
}
