import TDReviewCore
@testable import TDReviewSwiftProfile

/// Which tests link a change of `alpha()`, for the tests of E123.
enum CalledTestFixture {
    private static let production = "Sources/Ledger/Alpha.swift"

    /// The names of the tests in `files` (name → source without its imports) that link the changed `alpha()`, with
    /// `support` as a file of a test-support target.
    static func linking(_ files: [String: String], support: String = "") -> [String] {
        let hunks = LinkageFixture.hunks(
            path: production, base: "public func alpha() -> Int { 1 }", head: "public func alpha() -> Int { 2 }"
        )
        let sources = files.map { name, text in
            SourceFile(path: "Tests/LedgerTests/\(name).swift", contents: "import Testing\nimport XCTest\n\(text)\n")
        }
        let side = LinkageFixture.side(
            .head, manifest: LinkageFixture.staticManifest,
            files: sources + [
                SourceFile(path: production, contents: "public func alpha() -> Int { 2 }"),
                SourceFile(path: "Sources/TestKit/Kit.swift", contents: support),
            ]
        )
        return side.entries.values.flatMap(\.self)
            .filter { !side.matches(of: $0.key, span: $0.span, hunks: hunks).isEmpty }
            .map { ($0.key.suitePath + [$0.key.name]).joined(separator: ".") }
            .sorted()
    }
}
