import TDReviewCore

/// X3 (E46, E97): a declaration a compiler diagnostic refers to: its name, and its type when
/// the diagnostic says which (`type 'Price' has no member 'legacyTotal'`).
struct SwiftDiagnosticReference: Hashable, Sendable, Comparable {
    /// The referenced name; an initializer (`'init'`) reads as its type, as E44 names it.
    var name: String
    /// The type the diagnostic names for a member reference, by its last component; `nil` for a
    /// name the diagnostic quotes on its own (`cannot find 'truncated' in scope`).
    var container: String?

    /// A changed symbol of this name, and in this type when the diagnostic names one.
    func matches(_ symbol: ChangedSymbol) -> Bool {
        symbol.name == name && (container == nil || symbol.container == container)
    }

    /// By name, then container (NFR-1).
    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.name, lhs.container ?? "") < (rhs.name, rhs.container ?? "")
    }
}
