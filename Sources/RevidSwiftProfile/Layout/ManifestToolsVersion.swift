/// E84: a manifest's `swift-tools-version` specification, read the way SwiftPM's
/// `ToolsVersionParser.parse(utf8String:)` reads it (§12.8).
///
/// The specification is the first non-whitespace line: a comment marker (the run of `/` and
/// `*`), spacing, the label `swift-tools-version:` (any case), spacing, then the version
/// specifier up to a `;` or the line's end, which must be `<major>.<minor>[.<patch>]` with an
/// optional `-pre-release` and `+build` suffix and nothing else (not even trailing spaces).
/// Below 5.4 the line must follow the old spelling: only line feeds before it, exactly one
/// space after `//` and none after the label. When the first line is not a specification,
/// later lines are tried: the first well-formed one counts if it declares 6.0 or later, and
/// one below 6.0 is an error.
enum ManifestToolsVersion: Hashable, Sendable {
    /// A well-formed specification's version, padded to three parts.
    case version([Int])
    /// No comment marker where the specification belongs and none further down: SwiftPM takes
    /// 3.1 for `Package.swift` and stops with an error for a version-specific manifest.
    case unmarked
    /// Anything else SwiftPM rejects: an empty manifest, a misspelt label or version, the old
    /// spelling broken below 5.4, or a version below 6.0 after the first line.
    case malformed

    /// The specification `manifest` declares.
    init(manifest: String) {
        guard !manifest.isEmpty else {
            self = .malformed
            return
        }
        let first = Self.specification(manifest[...])
        if case .version = first {
            self = first
            return
        }
        var rest = manifest[...]
        while let newline = rest.firstIndex(where: \.isNewline) {
            rest = rest[rest.index(after: newline)...]
            if !rest.isEmpty, case .version(let version) = Self.specification(rest) {
                self = version.lexicographicallyPrecedes([6, 0, 0]) ? .malformed : .version(version)
                return
            }
        }
        self = first
    }

    /// Whether SwiftPM reads this version as `version` (three parts) or a later one.
    func isAtLeast(_ version: [Int]) -> Bool {
        guard case .version(let declared) = self else { return false }
        return !declared.lexicographicallyPrecedes(version)
    }

    /// SwiftPM's `_parse`: the specification on the first non-whitespace line of `text`.
    private static func specification(_ text: Substring) -> Self {
        let start = text.firstIndex { !$0.isWhitespace } ?? text.endIndex
        let leading = text[..<start]
        let line = text[start..<(text[start...].firstIndex(where: \.isNewline) ?? text.endIndex)]
        let markerEnd = line.firstIndex { $0 != "/" && $0 != "*" } ?? line.endIndex
        let marker = line[..<markerEnd]
        let labelStart = line[markerEnd...].firstIndex { !$0.isWhitespace } ?? line.endIndex
        let spacingAfterMarker = line[markerEnd..<labelStart]
        let snippet = line[labelStart...]
        let labelEnd: Substring.Index
        let versionStart: Substring.Index
        if snippet.lowercased().hasPrefix("swift-tools-version:"), let colon = snippet.firstIndex(of: ":") {
            labelEnd = snippet.index(after: colon)
            versionStart = snippet[labelEnd...].firstIndex { !$0.isWhitespace } ?? snippet.endIndex
        } else {
            versionStart = snippet.firstIndex(where: \.isNumber) ?? line.endIndex
            labelEnd = line[labelStart..<versionStart].firstIndex(where: \.isWhitespace) ?? versionStart
        }
        let label = line[labelStart..<labelEnd]
        let spacingAfterLabel = line[labelEnd..<versionStart]
        let specifier = line[versionStart..<(line[versionStart...].firstIndex(of: ";") ?? line.endIndex)]

        guard !marker.isEmpty else { return .unmarked }
        guard !label.isEmpty, !specifier.isEmpty, marker == "//", label.lowercased() == "swift-tools-version:",
              let version = version(specifier) else {
            return .malformed
        }
        let oldSpelling = leading.allSatisfy { $0 == "\n" } && spacingAfterMarker == " " && spacingAfterLabel.isEmpty
        guard !version.lexicographicallyPrecedes([5, 4, 0]) || oldSpelling else { return .malformed }
        return .version(version)
    }

    /// SwiftPM's tools-version pattern: `<major>.<minor>[.<patch>]`, then an optional
    /// `-<identifiers>` and `+<identifiers>` (dot-separated ASCII letters and digits), which are
    /// ignored.
    private static func version(_ specifier: Substring) -> [Int]? {
        var core = specifier
        var suffixes: [Substring] = []
        if let plus = core.firstIndex(of: "+") {
            suffixes.append(core[core.index(after: plus)...])
            core = core[..<plus]
        }
        if let dash = core.firstIndex(of: "-") {
            suffixes.append(core[core.index(after: dash)...])
            core = core[..<dash]
        }
        let identifiersAreValid = suffixes.allSatisfy { suffix in
            suffix.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { identifier in
                !identifier.isEmpty && identifier.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
            }
        }
        let parts = core.split(separator: ".", omittingEmptySubsequences: false)
        guard identifiersAreValid, (2...3).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part) else {
                return nil
            }
            numbers.append(number)
        }
        return numbers + Array(repeating: 0, count: 3 - numbers.count)
    }
}
