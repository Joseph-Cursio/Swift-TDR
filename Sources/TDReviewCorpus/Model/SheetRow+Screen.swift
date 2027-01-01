import TDReviewSwiftProfile

/// The run sheet's static-screen columns.
public extension SheetRow {
    /// Fills the screen columns from `entry`. A pull request that was not screened shows its
    /// status (`no-manifest`, `missing-commit`, `not-fetched`, `error`) in the classes column.
    mutating func apply(_ entry: ScreenEntry) {
        mergeMethod = entry.mergeMethod?.rawValue ?? ""
        landedBase = entry.landedBase ?? ""
        landedHead = entry.landedHead ?? ""
        guard let screen = entry.screen else {
            strata = []
            classes = entry.status.rawValue
            randomisedChangedRows = ""
            testDeclarationDiff = ""
            return
        }
        strata = screen.strata
        classes = screen.classes.keys.sorted().map { "\($0)=\(screen.classes[$0] ?? 0)" }.joined(separator: " ")
        randomisedChangedRows = String(screen.randomisedChangedRows)
        testDeclarationDiff = Self.declarationText(screen)
    }

    /// SW-9's manifest comparison in one word: `inherited-field` (a package-level field every
    /// target inherits differs), `test-declaration`, `none`, or `not-compared` (the manifests could
    /// not be compared).
    static func declarationText(_ screen: ScreenFields) -> String {
        if screen.inheritedFieldDiff == .differs {
            return "inherited-field"
        }
        switch screen.testDeclarationDiff {
        case .differs: return "test-declaration"
        case .same: return "none"
        case .notCompared: return "not-compared"
        }
    }
}
