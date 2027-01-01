/// NFR-9: local mode warns that the code under test runs with the user's privileges.
public enum LocalRunWarning {
    /// What `td-review pr` prints on standard error before it builds anything.
    public static func text(_ selection: RevisionSelection) -> String {
        "warning: td-review pr builds and runs the code of both commits (base \(selection.base.prefix(12)), "
            + "head \(selection.head.prefix(12))) on this machine without a sandbox. That code can read and change "
            + "your files and use your network access, so run it only on code you would run yourself (NFR-9)."
    }
}
