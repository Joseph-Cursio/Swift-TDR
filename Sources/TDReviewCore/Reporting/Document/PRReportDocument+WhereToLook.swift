public extension PRReportDocument {
    /// One where-to-look entry of a finding (FI-6, WL-1).
    struct WhereToLookEntry: Hashable, Sendable, Encodable {
        /// `hunk`, `diagnostic-hunk`, `support-file`, `helper-file`,
        /// `no-changed-symbol-referenced`, `diagnostics-name-no-changed-symbol` or `linkage-not-built`.
        public var kind: String
        public var hunk: HunkRef?
        /// `static` or `stack`, for `hunk`.
        public var link: LinkMethod?
        /// The file, for `support-file` and `helper-file`.
        public var path: String?

        init(_ entry: WhereToLook) {
            switch entry {
            case let .hunk(id, method):
                kind = "hunk"
                hunk = HunkRef(id)
                link = method

            case .diagnosticHunk(let id):
                kind = "diagnostic-hunk"
                hunk = HunkRef(id)

            case .supportFile(let file):
                kind = "support-file"
                path = file

            case .helperFile(let file):
                kind = "helper-file"
                path = file

            case .noChangedSymbolReferenced:
                kind = "no-changed-symbol-referenced"

            case .diagnosticsNameNoChangedSymbol:
                kind = "diagnostics-name-no-changed-symbol"

            case .linkageNotBuilt:
                kind = "linkage-not-built"
            }
        }
    }
}
