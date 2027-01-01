import TDReviewCore

/// X3's diagnostic hunks (E46, E97): the declarations an R10 DNC(unit) cell's compiler
/// diagnostics refer to, matched against the hunks' changed base symbols.
///
/// A diagnostic quotes more than the declarations it is about: the type a member was looked up
/// in, the types of a conversion, argument labels and keywords. Each quoted span is read by the
/// words before it. A span after `type` is a type in context, never a reference, though it is the
/// container of the message's member references when it is the message's only type (`value of type
/// 'Money' has no member 'rounded'`); `cannot find type 'Money' in scope` refers to `Money`. A span
/// after `member`, `method`, `property`, `subscript` or `case` is a member, a reference only with
/// that container: without one the name alone could be any type's member, a library's included,
/// so it names nothing. A span after `argument`, `parameter`, `label`, `labels`, `module`, `have`
/// or `expected` names nothing. Any other span is a name on its own, matched by name like E45's
/// references.
enum SwiftDiagnosticNames {
    /// The words before a quoted span that make it a member of the message's type.
    private static let memberWords: Set<String> = ["member", "method", "property", "subscript", "case"]
    /// The words before a quoted span that make it something other than a declaration.
    private static let excludedWords: Set<String> = [
        "argument", "parameter", "label", "labels", "module", "have", "expected",
    ]
    /// Keywords a diagnostic quotes (`'let' declarations cannot be computed properties`).
    private static let keywords: Set<String> = [
        "Any", "AnyObject", "Self", "async", "await", "class", "enum", "extension", "false", "fileprivate",
        "final", "func", "import", "inout", "internal", "lazy", "let", "mutating", "nil", "nonisolated",
        "nonmutating", "open", "override", "package", "private", "protocol", "public", "rethrows", "return",
        "self", "some", "static", "struct", "super", "throws", "true", "try", "unowned", "var", "weak",
    ]

    /// The declarations the issues' messages and details refer to, sorted and deduplicated. A
    /// repaired file's DNC cell carries the compiler's diagnostics in its details, each
    /// `path:line: message` with the issue's own path (E97); only the message is read, so a quote
    /// in the path pairs with nothing. A quoted declaration name such as `'convert(_:rate:)'` reads
    /// as its base name, a dotted one such as `'Ledger.Money'` as its last component; anything else
    /// quoted (a type with generic arguments, an expression) is left out.
    static func references(in issues: [IssueEvidence]) -> [SwiftDiagnosticReference] {
        var found: Set<SwiftDiagnosticReference> = []
        for issue in issues {
            for text in [issue.message] + issue.details.map({ message(of: $0, at: issue.location) }) {
                found.formUnion(references(inMessage: text))
            }
        }
        return found.sorted()
    }

    /// The hunks with a base symbol one of `references` matches, sorted.
    static func hunks(referencedBy references: [SwiftDiagnosticReference], in hunks: [ProductionHunk]) -> [HunkID] {
        hunks
            .filter { hunk in hunk.baseSymbols.contains { symbol in references.contains { $0.matches(symbol) } } }
            .map(\.id)
            .sorted()
    }

    /// E97: a detail's message, without the `path:line: ` prefix when it names the issue's path.
    static func message(of detail: String, at location: IssueLocation?) -> String {
        guard let path = location?.path, detail.hasPrefix(path + ":") else {
            return detail
        }
        let rest = detail.dropFirst(path.count + 1)
        let digits = rest.prefix { $0.isASCII && $0.isNumber }
        let afterLine = rest.dropFirst(digits.count)
        guard !digits.isEmpty, afterLine.hasPrefix(": ") else {
            return detail
        }
        return String(afterLine.dropFirst(2))
    }

    /// The references one diagnostic message makes (the type's own documentation has the rules).
    static func references(inMessage text: String) -> [SwiftDiagnosticReference] {
        var quotes: [(role: Role, text: String)] = []
        var previousEnd = text.startIndex
        for match in text.matches(of: /'([^'\n]+)'/) {
            quotes.append((role(before: text[previousEnd ..< match.range.lowerBound]), String(match.output.1)))
            previousEnd = match.range.upperBound
        }
        let types = Set(quotes.filter { $0.role == .type }.compactMap { typeName($0.text) })
        let container = types.count == 1 ? types.first : nil
        return quotes.compactMap { quote -> SwiftDiagnosticReference? in
            guard let name = identifier(quote.text), !keywords.contains(name) else {
                return nil
            }
            switch quote.role {
            case .subject:
                return SwiftDiagnosticReference(name: name, container: nil)

            case .member:
                guard let container else {
                    return nil
                }
                return SwiftDiagnosticReference(name: name == "init" ? container : name, container: container)

            case .type, .excluded:
                return nil
            }
        }
    }

    /// What a quoted span is, by the last words before it.
    private enum Role {
        case subject, member, type, excluded
    }

    private static func role(before text: Substring) -> Role {
        let words = text.lowercased().split { !$0.isLetter }
        guard let last = words.last.map(String.init) else {
            return .subject
        }
        if last == "type" {
            return words.dropLast().last == "find" ? .subject : .type
        }
        if memberWords.contains(last) {
            return .member
        }
        return excludedWords.contains(last) ? .excluded : .subject
    }

    /// A quoted type's name as E44 spells a container: `'Ledger.Money'` reads `Money`,
    /// `'Price.Type'` `Price`, `'Box<Int>'` `Box`.
    private static func typeName(_ quoted: String) -> String? {
        var text = Substring(quoted)
        for suffix in [".Type", ".Protocol"] where text.hasSuffix(suffix) {
            text = text.dropLast(suffix.count)
        }
        let base = text.split(separator: "<", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
        return identifier(String(base))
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
