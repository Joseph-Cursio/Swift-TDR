import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Finding 9 (profile half): silencing traits are in `traits` as display text (D7), so a
/// changed `.enabled(if:)` condition or a removed `.disabled` is a trait change and the row
/// reads Support-affected with cause `trait`, not Unchanged.
@Suite("Silencing trait changes are trait changes (D7, D4)")
struct SilencingTraitChangeTests {
    private static let path = "Tests/AppTests/T.swift"

    @Test("Finding 9: a changed .enabled(if:) condition is Support-affected (cause trait)")
    func changedCondition() throws {
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: "struct S { @Test(.enabled(if: isCI)) func t() { #expect(1 == 1) } }",
            head: "struct S { @Test(.enabled(if: !isCI)) func t() { #expect(1 == 1) } }"
        )
        let row = try RevisionPairFixture.row("AppTests.S/t()", in: result)
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses == [SupportCause(kind: .trait, path: Self.path)])
    }

    @Test("Finding 9: removing .disabled is Support-affected (cause trait), not Silenced")
    func removedDisabled() throws {
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: #"struct S { @Test(.disabled("x")) func t() { #expect(1 == 1) } }"#,
            head: "struct S { @Test func t() { #expect(1 == 1) } }"
        )
        let row = try RevisionPairFixture.row("AppTests.S/t()", in: result)
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses.map(\.kind) == [.trait])
    }

    @Test("D7: the traits carry each silencing trait's text in source order")
    func traitTexts() throws {
        let entry = try BodyFixture.entry("@Test(.tags(.a), .enabled(if: Env.ci), .disabled()) func t() {}")
        #expect(entry.traits == [".tags(.a)", ".enabled(if: Env.ci)", ".disabled()"])
        #expect(entry.silenceMarkers == ["disabled", "enabled-if"])
    }
}
