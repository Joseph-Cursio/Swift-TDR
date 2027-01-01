/// The copies of `.td-review.yml` a scenario describes, and the other files `--config` can name (E57).
struct ConfigFiles: Equatable {
    /// One commit's `.td-review.yml`: its text, or that the commit has none.
    enum Copy: Equatable {
        case text(String)
        case absent

        var text: String? {
            switch self {
            case .text(let text): text
            case .absent: nil
            }
        }
    }

    /// The commit the pull request branched off, which is the base commit unless `--base` names another (IN-1).
    var base: Copy?
    /// The pull request's last commit; nil when the scenario says nothing of it, and it has the base's copy.
    var head: Copy?
    /// The last commit of main, when main went on after the pull request branched off.
    var main: Copy?
    /// Files in the checkout's package directory whose text is in no commit, by name.
    var uncommitted: [String: String] = [:]
    /// The `.revid.yml` in every commit, as the file was called before (E150).
    var former: String?
    /// The package's directory below the repository root; empty when it is the root.
    var package = ""
    /// The repository root's own `.td-review.yml`, in every commit, when the package is below the root.
    var atRoot: String?
}
