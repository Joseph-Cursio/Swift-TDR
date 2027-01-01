@testable import TDReviewCore
import Testing

/// E59: snapshot globs over whole package-relative paths.
@Suite("CF-1: snapshot globs")
struct GlobPatternTests {
    @Test("`**` spans zero or more directories; `*` and `?` stay inside one", arguments: [
        ("**/__Snapshots__/**", "Tests/AppTests/__Snapshots__/view.png", true),
        ("**/__Snapshots__/**", "__Snapshots__/a/b.txt", true),
        ("**/__Snapshots__/**", "Tests/AppTests/Snapshots/view.png", false),
        ("Tests/Golden/*.txt", "Tests/Golden/a.txt", true),
        ("Tests/Golden/*.txt", "Tests/Golden/sub/a.txt", false),
        ("Tests/Golden/*.txt", "Tests/Golden/a.txt.bak", false),
        ("Snapshots/**", "Snapshots", true),
        ("snap-?.json", "snap-1.json", true),
        ("snap-?.json", "snap-10.json", false),
        ("./Snapshots/*.png", "Snapshots/a.png", true),
        ("**", "anything/at/all", true),
    ])
    func matches(_ pattern: String, _ path: String, _ expected: Bool) {
        #expect(GlobPattern(pattern).matches(path) == expected)
    }

    @Test("A declared snapshot is never Swift source")
    func swiftExcluded() {
        let declarations = ClassificationDeclarations(snapshots: [GlobPattern("Snapshots/**")])
        #expect(declarations.isSnapshot("Snapshots/a.png"))
        #expect(!declarations.isSnapshot("Snapshots/Recorder.swift"))
    }
}
