/// The submodule commits ``SubmoduleFetcher`` could not make present, as `<path>@<commit>`.
struct FetchedSubmodules: Hashable, Sendable {
    /// The ones no remote has (or whose path or URL is refused), sorted.
    var missing: [String] = []
    /// The ones whose fetch got no answer, sorted.
    var unfetched: [String] = []
    /// git's message for the first of `unfetched`.
    var detail: String?

    /// Files `commits` (as `<path>@<commit>`) under `outcome`; a present one is in neither list.
    mutating func record(_ commits: [String], _ outcome: FetchOutcome) {
        switch outcome {
        case .present:
            break

        case .absent:
            missing = (missing + commits).sorted()

        case .unreached(let message):
            unfetched = (unfetched + commits).sorted()
            detail = detail ?? message
        }
    }

    /// Adds a nested repository's lists.
    mutating func merge(_ nested: Self) {
        missing = (missing + nested.missing).sorted()
        unfetched = (unfetched + nested.unfetched).sorted()
        detail = detail ?? nested.detail
    }
}
