/// IN-1, E153: `td-review pr` was given, or found, the same commit for both sides. Building and testing it twice could
/// only say that nothing changed, which a reader would take for a verdict on a pull request nobody looked at.
public struct SameCommitError: Error, Hashable, Sendable, CustomStringConvertible {
    /// What is wrong, then how to go on.
    public var description: String

    /// `nil` when the two commits differ. `bothGiven`: the user named both.
    public init?(_ selection: RevisionSelection, bothGiven: Bool) {
        guard selection.base == selection.head else {
            return nil
        }
        let problem = "base and head are the same commit, so there is nothing to compare"
        description = bothGiven ? problem : """
            \(problem)
            For a pull request, check it out first (gh pr checkout 12), then run td-review pr
            If it is merged already, name the commit that merged it: td-review pr --base <commit>~1 --head <commit>
            For your own work, commit it first, or name the commit it started from: td-review pr --base <commit>
            """
    }
}
