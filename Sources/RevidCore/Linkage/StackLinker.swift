/// WL-1's `[stack]` linkage: the production frames of an ERROR or CRASH cell intersected with
/// the hunks on the matching side (the pre-image for old code, the post-image for new).
///
/// E45: built in core, never fed by the Swift profile, whose channels declare
/// `stack_frames = false` (E4).
public enum StackLinker {
    /// The `[stack]` links of `frames` on `side`: one per hunk whose lines on that side (from its
    /// first to its last changed line) hold a frame of the same package-relative path. A hunk
    /// with no lines on `side` (a pure insertion read on the base side, a pure deletion on the
    /// head side) is never linked. Links carry no symbols; sorted by hunk.
    public static func links(frames: [IssueLocation], hunks: [ProductionHunk], side: Revision) -> [HunkLink] {
        hunks
            .filter { hunk in
                guard let span = side == .base ? hunk.preImage : hunk.postImage else {
                    return false
                }
                return frames.contains { $0.path == hunk.path && (span.start...span.end).contains($0.line) }
            }
            .map { HunkLink(hunk: $0.id, via: .stack, sides: [side], symbols: []) }
            .sorted()
    }
}
