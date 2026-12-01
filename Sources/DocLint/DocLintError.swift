/// Why the linter could not run.
public enum DocLintError: Error, CustomStringConvertible, Equatable {
    /// A file the definitions come from is missing or unreadable.
    case missingDefinitions(path: String)

    /// The message printed on standard error.
    public var description: String {
        switch self {
        case let .missingDefinitions(path):
            "doc-lint: cannot read \(path); pass the repository root with --root"
        }
    }
}
