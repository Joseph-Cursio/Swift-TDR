import Foundation

/// One file's text prepared for repeated regular-expression searches: stored once as UTF-16
/// (so each search does not re-encode the file), with the spans no reference is read from.
struct TextScan {
    /// The text, backed by `storage`.
    let text: String
    /// The same text as a UTF-16 Foundation string, for substrings by offset.
    private let storage: NSMutableString
    /// Its length in UTF-16 units.
    let length: Int
    /// URLs and Markdown link targets, ascending.
    private let excluded: [NSRange]

    private static let options: NSRegularExpression.MatchingOptions = [.withTransparentBounds, .withoutAnchoringBounds]
    private static let url = DefinitionParser.regex(#"https?://[^\s<>"'`)\]]+"#)
    private static let linkTarget = DefinitionParser.regex(#"\]\([^)\s]*\)"#)

    init(text: String) {
        let utf16 = NSMutableString(string: text)
        let bridged = utf16 as String
        let whole = NSRange(location: 0, length: utf16.length)
        self.text = bridged
        storage = utf16
        length = utf16.length
        excluded = [Self.url, Self.linkTarget]
            .flatMap { $0.matches(in: bridged, range: whole).map(\.range) }
            .sorted { $0.location < $1.location }
    }

    /// Calls `body` for each match of `pattern` that starts outside the excluded spans, resuming
    /// the search at the offset `body` returns (the end of what it consumed).
    func forEachToken(_ pattern: NSRegularExpression, body: (NSTextCheckingResult) -> Int) {
        var cursor = 0
        while cursor < length,
              let match = pattern.firstMatch(
                  in: text, options: Self.options, range: NSRange(location: cursor, length: length - cursor)
              ) {
            if isExcluded(match.range.location) {
                cursor = NSMaxRange(match.range)
            } else {
                cursor = max(body(match), NSMaxRange(match.range))
            }
        }
    }

    /// The match of `pattern` starting exactly at `offset`, if any.
    func anchored(_ pattern: NSRegularExpression, at offset: Int) -> NSTextCheckingResult? {
        guard offset < length else { return nil }
        return pattern.firstMatch(
            in: text,
            options: Self.options.union(.anchored),
            range: NSRange(location: offset, length: length - offset)
        )
    }

    /// Capture group `index` of `match`, or nil when it did not take part.
    func group(_ index: Int, of match: NSTextCheckingResult) -> String? {
        let range = match.range(at: index)
        guard range.location != NSNotFound else { return nil }
        return storage.substring(with: range)
    }

    /// The text at `span` (UTF-16 offsets) with the comment or quote markers of wrapped lines
    /// dropped and each run of whitespace collapsed to one space.
    func collapsedText(_ span: Range<Int>) -> String {
        storage.substring(with: NSRange(location: span.lowerBound, length: span.count))
            .replacingOccurrences(of: #"\n[ \t]*(?:/{2,}|>)"#, with: "\n", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private func isExcluded(_ offset: Int) -> Bool {
        excluded.contains { NSLocationInRange(offset, $0) }
    }
}
