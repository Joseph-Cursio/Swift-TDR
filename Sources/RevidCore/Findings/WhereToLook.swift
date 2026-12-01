/// One "where to look" entry of a finding (FI-6, WL-1).
public enum WhereToLook: Hashable, Sendable, Codable {
    /// A production hunk the row links to, and how.
    case hunk(HunkID, LinkMethod)
    /// X3: a changed hunk the row's R10 diagnostics name.
    case diagnosticHunk(HunkID)
    /// A support file that made the row Support-affected (CL-2).
    case supportFile(String)
    /// The row references no changed symbol (WL-1).
    case noChangedSymbolReferenced
    /// X3: the R10 diagnostics name no changed symbol.
    case diagnosticsNameNoChangedSymbol
    /// Static linkage did not run.
    case linkageNotBuilt

    /// The kinds RP-5's document writes (E53), in declaration order.
    public static let kinds = [
        "hunk", "diagnostic-hunk", "support-file", "no-changed-symbol-referenced",
        "diagnostics-name-no-changed-symbol", "linkage-not-built",
    ]

    /// The entry as the report prints it; `shortPath` shortens a hunk's path.
    public func text(shortPath: (String) -> String) -> String {
        switch self {
        case let .hunk(id, method):
            "\(shortPath(id.path)):\(id.lines) [\(method.rawValue)]"

        case .diagnosticHunk(let id):
            "\(shortPath(id.path)):\(id.lines) [diagnostic]"

        case .supportFile(let path):
            "\(shortPath(path)) [support]"

        case .noChangedSymbolReferenced:
            "no changed symbol referenced"

        case .diagnosticsNameNoChangedSymbol:
            "diagnostics name no changed symbol"

        case .linkageNotBuilt:
            "static linkage not built"
        }
    }
}
