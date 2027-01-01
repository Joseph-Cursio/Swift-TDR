@testable import TDReviewCore

/// X3's three states (E46, §7.7): linkage not built, diagnostics naming a hunk no new or modified
/// row links (raised), a hunk such a row links, and diagnostics naming no changed symbol.
enum X3RuleCases {
    private static let hunk = FindingsFixture.hunk("Sources/Lib/A.swift", 3, 4)

    private static func gone() -> MatrixRow {
        FindingsFixture.row(.dropped, [.r00: .pass, .r10: .dncUnit], name: "gone()")
    }

    static let all: [RuleCase] = [
        RuleCase("X3 without linkage", gone(), primary: .x03, absent: [.gate])
            .at(.note)
            .looking("static linkage not built"),
        RuleCase("X3 raised when no new or modified row links its diagnostics' hunk", gone(), primary: .x03)
            .at(.suspicious)
            .looking("Sources/Lib/A.swift:3-4 [diagnostic]")
            .linkage(FindingsFixture.linkage([:], diagnostics: ["gone()": [hunk]])),
        RuleCase("X3 stays note when a new row links its diagnostics' hunk", gone(), primary: .x03)
            .at(.note)
            .looking("Sources/Lib/A.swift:3-4 [diagnostic]")
            .also(FindingsFixture.row(.new, [.r01: .fail(site: .assertion), .r11: .pass], name: "new()"))
            .linkage(FindingsFixture.linkage(["new()": [hunk]], diagnostics: ["gone()": [hunk]])),
        RuleCase("X3 stays note when its diagnostics name no changed symbol", gone(), primary: .x03)
            .at(.note)
            .looking("diagnostics name no changed symbol")
            .linkage(FindingsFixture.linkage([:], diagnostics: ["gone()": []])),
    ]
}
