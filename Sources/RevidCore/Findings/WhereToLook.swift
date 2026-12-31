/// One "where to look" entry of a finding (FI-6, WL-1).
public enum WhereToLook: Hashable, Sendable, Codable {
    /// A production hunk the row links to, and how.
    case hunk(HunkID, LinkMethod)
    /// X3: a changed hunk the row's R10 diagnostics name.
    case diagnosticHunk(HunkID)
    /// A support file that made the row Support-affected (CL-2).
    case supportFile(String)
    /// E106: another file with a helper the change edits or adds, and that the test folds or calls.
    case helperFile(String)
    /// The row references no changed symbol (WL-1).
    case noChangedSymbolReferenced
    /// X3: the R10 diagnostics name no changed symbol.
    case diagnosticsNameNoChangedSymbol
    /// Static linkage did not run.
    case linkageNotBuilt

    /// The kinds RP-5's document writes (E53), in declaration order.
    public static let kinds = [
        "hunk", "diagnostic-hunk", "support-file", "helper-file", "no-changed-symbol-referenced",
        "diagnostics-name-no-changed-symbol", "linkage-not-built",
    ]

    /// A changed helper's file, printed beside the place that a row without one would show.
    var helperFile: String? {
        if case .helperFile(let path) = self { path } else { nil }
    }

    var isHelperFile: Bool { helperFile != nil }

    var isSupportFile: Bool {
        if case .supportFile = self { true } else { false }
    }

    /// The entry as the report prints it; `shortPath` shortens a path. A support file can have any name, so it is
    /// quoted as D22 says (E125).
    public func text(shortPath: (String) -> String) -> String {
        switch self {
        case let .hunk(id, method):
            "\(shortPath(id.path)):\(id.lines) [\(method.rawValue)]"

        case .diagnosticHunk(let id):
            "\(shortPath(id.path)):\(id.lines) [diagnostic]"

        case .supportFile(let path):
            "\(ClassificationTextQuoting.quoted(shortPath(path))) [support]"

        case .helperFile(let path):
            "\(shortPath(path)) [helper]"

        case .noChangedSymbolReferenced:
            "no changed symbol referenced"

        case .diagnosticsNameNoChangedSymbol:
            "diagnostics name no changed symbol"

        case .linkageNotBuilt:
            "static linkage not built"
        }
    }
}
