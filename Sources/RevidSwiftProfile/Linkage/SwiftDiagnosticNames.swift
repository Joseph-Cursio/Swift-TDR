import RevidCore

/// X3's diagnostic hunks (E46): the names an R10 DNC(unit) cell's compiler diagnostics quote,
/// matched against the hunks' changed base symbols.
enum SwiftDiagnosticNames {
    /// The identifiers single-quoted in the issues' messages (`cannot find 'truncated' in
    /// scope`, `value of type 'Money' has no member 'rounded'`), sorted and deduplicated. A
    /// quoted declaration name such as `'convert(_:rate:)'` reads as its base name, a dotted
    /// one such as `'Ledger.Money'` as its last component; anything else quoted (a type with
    /// generic arguments, an expression) is left out.
    static func names(in issues: [IssueEvidence]) -> [String] {
        var names: Set<String> = []
        for issue in issues {
            for match in issue.message.matches(of: /'([^'\n]+)'/) {
                if let name = identifier(String(match.output.1)) {
                    names.insert(name)
                }
            }
        }
        return names.sorted()
    }

    /// The hunks with a base symbol whose name is in `names`, sorted.
    static func hunks(named names: [String], in hunks: [ProductionHunk]) -> [HunkID] {
        let wanted = Set(names)
        return hunks
            .filter { hunk in hunk.baseSymbols.contains { wanted.contains($0.name) } }
            .map(\.id)
            .sorted()
    }

    private static func identifier(_ quoted: String) -> String? {
        let base = quoted.split(separator: "(", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
        let last = base.split(separator: ".").last.map(String.init) ?? ""
        let name = last.filter { $0 != "`" }
        func isLetter(_ scalar: Unicode.Scalar) -> Bool {
            scalar == "_" || scalar.properties.isAlphabetic
        }
        guard let first = name.unicodeScalars.first, isLetter(first),
              name.unicodeScalars.allSatisfy({ isLetter($0) || $0.properties.numericType != nil }) else {
            return nil
        }
        return name
    }
}
