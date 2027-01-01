import TDReviewCore
import Testing

/// CL-7, E44: hunk identity in one file, and a diff that compares lines exactly.
@Suite("Line hunks: identity and exact comparison (CL-7, E44)")
struct LineHunkIdentityTests {
    @Test("A pure deletion numbered by its pre-image never shares an ID with a later post-image span")
    func deletionAndModificationIDs() throws {
        let old = (1...100).map { "line \($0)" }
        var new = Array(old[20..<29]) + Array(old[31..<51])
        new += ["changed 52", "changed 53"] + Array(old[53...])
        let hunks = LineDiff.hunks(LineDiff.edits(old: old, new: new))
        let ids = hunks.map { $0.id(path: "M.swift") }
        #expect(ids == [
            HunkID(path: "M.swift", start: 1, end: 20, removed: true),
            HunkID(path: "M.swift", start: 30, end: 31, removed: true),
            HunkID(path: "M.swift", start: 30, end: 31, removed: false),
        ])
        #expect(Set(ids).count == 3)
        // NFR-1: by path and numbers, then the post-image before the pre-image.
        #expect(ids.sorted() == [ids[0], ids[2], ids[1]])
        let deletion = try #require(ids.dropFirst().first)
        #expect(deletion.description == "M.swift:30-31 (removed)")
        #expect(ids.last?.description == "M.swift:30-31")
    }

    @Test("An NFC line that becomes NFD is one hunk, though Swift's == calls the lines equal")
    func normalisationForms() {
        let composed = "let name = \"caf\u{E9}\""
        let decomposed = "let name = \"cafe\u{301}\""
        #expect(composed == decomposed)
        let hunks = LineDiff.hunks(LineDiff.edits(old: ["a", composed, "b"], new: ["a", decomposed, "b"]))
        #expect(hunks.count == 1)
        #expect(hunks.first?.id(path: "N.swift") == HunkID(path: "N.swift", start: 2, end: 2))
    }
}
