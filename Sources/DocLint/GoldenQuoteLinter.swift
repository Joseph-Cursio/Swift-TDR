import Foundation

/// M0's second doc-lint (§16): every quoted acceptance string that names an Appendix A golden occurs in that golden.
///
/// The unit is a sentence of an acceptance cell (a table column whose header says "acceptance"). A sentence that names
/// `Appendix A`, `Appendix A.4` or `A.1's` binds each `"quoted"` string in it to that golden. No other quote is read,
/// because nothing says what to compare it with: FI-10's `held: n; …` is a template, and CM-3's work-in-progress
/// fixture is not Appendix A. Only the fenced blocks of Appendix A are read: its prose also quotes retired and
/// M1-only wording, and A.4's tables hold no quoted string yet. Goldens wrap long lines, so both sides are compared
/// with whitespace collapsed.
public struct GoldenQuoteLinter: Sendable {
    /// The PRD.
    let specification: SourceText
    /// The committed M1-variant terminal report's text, or nil when it is missing.
    let m1Golden: String?

    /// Creates a linter over the PRD and the M1 variant's committed golden.
    public init(specification: SourceText, m1Golden: String?) {
        self.specification = specification
        self.m1Golden = m1Golden
    }

    private static let row = DefinitionParser.regex(
        #"^\|\s*(?:\*\*)?((?:\#(RequirementFamilies.alternation))-\d+[a-z]?)(?:\*\*)?\s*\|"#
    )
    private static let goldenName = DefinitionParser.regex(#"\bAppendix A(\.\d+)?|(?<![A-Za-z0-9.])A(\.\d+)(?='s\b)"#)

    /// The quoted acceptance strings that name a golden, in document order.
    public func quotes() -> [GoldenQuote] {
        var found: [GoldenQuote] = []
        var acceptance: [Int] = []
        for (number, line) in DefinitionParser.proseLines(of: specification.text) {
            guard line.hasPrefix("|") else {
                acceptance = []
                continue
            }
            let cells = Self.cells(of: line)
            if acceptance.isEmpty, cells.first?.lowercased() == "id" {
                acceptance = cells.indices.filter { cells[$0].lowercased().contains("acceptance") }
                continue
            }
            let range = NSRange(line.startIndex..., in: line)
            guard let match = Self.row.firstMatch(in: line, range: range),
                  let id = Range(match.range(at: 1), in: line) else { continue }
            for sentence in acceptance.filter(cells.indices.contains).flatMap({ Self.sentences(of: cells[$0]) }) {
                let goldens = Self.goldens(namedIn: sentence)
                guard !goldens.isEmpty else { continue }
                found += Self.quoted(in: sentence).map {
                    GoldenQuote(requirement: String(line[id]), line: number, text: $0, goldens: goldens)
                }
            }
        }
        return found
    }

    /// One violation per quote that a golden its sentence names does not contain.
    public func violations() -> [DocLintViolation] {
        quotes().flatMap { quote in
            quote.goldens.compactMap { golden in
                guard let printed = text(of: golden) else {
                    return violation(quote, "names \(golden.name), which is missing")
                }
                guard !printed.contains(quote.text) else { return nil }
                return violation(quote, "\"\(quote.text)\" is not in \(golden.name)")
            }
        }
    }

    private func violation(_ quote: GoldenQuote, _ message: String) -> DocLintViolation {
        DocLintViolation(
            path: specification.path, line: quote.line, message: "\(quote.requirement)'s acceptance: \(message)"
        )
    }

    // MARK: - Goldens

    private func text(of golden: GoldenQuote.Golden) -> String? {
        switch golden {
        case .m1Variant:
            m1Golden.map(Self.collapsed)

        case let .section(id):
            section(id).map(Self.collapsed)
        }
    }

    /// The fenced blocks from the heading that defines `id` to the next heading of its level or above.
    private func section(_ id: String) -> String? {
        guard let start = DefinitionParser.sections(in: specification)[id]?.lines.first else { return nil }
        let lines = specification.text.split(separator: "\n", omittingEmptySubsequences: false)
        let level = lines[start - 1].prefix { $0 == "#" }.count
        let next = DefinitionParser.proseLines(of: specification.text).first { number, line in
            let hashes = line.prefix { $0 == "#" }.count
            return number > start && hashes > 0 && hashes <= level && line.dropFirst(hashes).hasPrefix(" ")
        }
        var fenced: [Substring] = []
        var inFence = false
        for line in lines[start..<(next.map { $0.0 - 1 } ?? lines.count)] {
            if line.hasPrefix("```") {
                inFence.toggle()
            } else if inFence {
                fenced.append(line)
            }
        }
        return fenced.joined(separator: "\n")
    }

    private static func goldens(namedIn sentence: String) -> [GoldenQuote.Golden] {
        let unquoted = NSMutableString(string: sentence)
        for quote in quotedSpans(in: sentence).reversed() {
            unquoted.replaceCharacters(in: NSRange(quote, in: sentence), with: "")
        }
        let text = unquoted as String
        var goldens: [GoldenQuote.Golden] = []
        for match in goldenName.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            let suffix = [1, 2].compactMap { Range(match.range(at: $0), in: text) }.first.map { String(text[$0]) } ?? ""
            let golden = GoldenQuote.Golden.section("§A" + suffix)
            if !goldens.contains(golden) { goldens.append(golden) }
        }
        return !goldens.isEmpty && text.contains("M1 variant") ? [.m1Variant] : goldens
    }

    // MARK: - Reading a cell

    /// A table row's cells, trimmed; `\|` is a bar inside a cell.
    static func cells(of line: String) -> [String] {
        let marker = "\u{0}"
        var parts = line.replacingOccurrences(of: "\\|", with: marker)
            .split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.replacingOccurrences(of: marker, with: "|").trimmingCharacters(in: .whitespaces) }
        if parts.first?.isEmpty == true { parts.removeFirst() }
        if parts.last?.isEmpty == true { parts.removeLast() }
        return parts
    }

    /// The cell's sentences: split at `<br>` and after a full stop before a space, except inside quotes and code.
    static func sentences(of cell: String) -> [String] {
        cell.components(separatedBy: "<br>").flatMap { part in
            var sentences: [String] = []
            var current = ""
            var inQuote = false
            var inCode = false
            for character in part {
                if character == "`", !inQuote { inCode.toggle() }
                if character == "\"", !inCode { inQuote.toggle() }
                if character == " ", current.hasSuffix("."), !inQuote, !inCode {
                    sentences.append(current)
                    current = ""
                } else {
                    current.append(character)
                }
            }
            return (sentences + [current]).filter { !$0.isEmpty }
        }
    }

    /// The strings between double quotes, whitespace collapsed.
    static func quoted(in sentence: String) -> [String] {
        quotedSpans(in: sentence).map { collapsed(String(sentence[$0].dropFirst().dropLast())) }
    }

    /// The spans of the quoted strings, quotes included.
    private static func quotedSpans(in sentence: String) -> [Range<String.Index>] {
        var spans: [Range<String.Index>] = []
        var start: String.Index?
        for index in sentence.indices where sentence[index] == "\"" {
            if let open = start {
                spans.append(open..<sentence.index(after: index))
                start = nil
            } else {
                start = index
            }
        }
        return spans
    }

    private static func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
