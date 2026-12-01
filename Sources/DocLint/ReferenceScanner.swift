import Foundation

/// Reads references from one file's text (`ReferencePatterns` holds the expressions).
///
/// - Requirements: a known prefix, `-`, a number and an optional suffix letter, standing alone
///   (`NG-1` is not `G-1`; `SW-16ab` is nothing). A range follows with an en or em dash
///   (`EX-1–6`, `RP-1–RP-3`, `UC-5a–d`), or with a hyphen, ` - `, ` to ` or ` through ` and the
///   prefix repeated (`NFR-8 to NFR-10`); a tight hyphen, `to` or `through` may also drop it when
///   the end stops at punctuation (`NFR-8 to 10.`). A list follows with `,`, `and` or `or` and bare
///   numbers that inherit the prefix (`IN-1–3, 6`), but only when each ends at punctuation or a
///   line end, so `SW-23, 2,000 tests` names SW-23 alone; after `/` a word may follow
///   (`the VA-7/8/9 profiles`). A list continues past a parenthetical without digits
///   (`CM-16 (coverage half), 18–20`).
/// - Decisions: `D<n>` / `E<n>`, with ranges like a requirement's (`E13–E62`, `E63-E81`,
///   `E13 to 15.`) and bare-number lists (`D1, 2`).
/// - Sections: `§` and a number path (`§12.6`, `§A.1`, `§ 12`), and `Appendix A` / `Appendix A.1`
///   written out; ranges with a dash or a tight hyphen (`§7.6–§7.8`, `§7.6-7.8`), where a bare
///   end shallower than the start stays under its parent (`§12.8–10` is §12.8, §12.9, §12.10).
///   `§§` takes a list (`§§1–11 and 13–17`), and so does `§` when each bare path ends at
///   punctuation (`§7.6, 7.8.`). A path followed by a letter (`§4b`) belongs to another
///   document: PRD section numbers carry none.
/// - Ranges and lists may wrap to the next line of a comment or quote (`///`, `//`, `>`).
/// - Nothing inside a URL or a Markdown link target is read.
struct ReferenceScanner {
    /// The kinds read.
    let kinds: Set<ReferenceKind>

    /// Every reference in `text`.
    func scan(_ text: String) -> ScanResult {
        let scan = TextScan(text: text)
        var result = ScanResult()
        if kinds.contains(.requirement) {
            scan.forEachToken(ReferencePatterns.requirementToken) { requirement($0, in: scan, into: &result) }
        }
        if kinds.contains(.decision) {
            scan.forEachToken(ReferencePatterns.decisionToken) { decision($0, in: scan, into: &result) }
        }
        if kinds.contains(.section) {
            scan.forEachToken(ReferencePatterns.sectionToken) { section($0, in: scan, into: &result) }
            scan.forEachToken(ReferencePatterns.appendixToken) { section($0, in: scan, into: &result) }
        }
        return result
    }

    // MARK: - Requirements

    private func requirement(_ match: NSTextCheckingResult, in scan: TextScan, into result: inout ScanResult) -> Int {
        let prefix = scan.group(1, of: match) ?? ""
        let start = Self.numbered(scan, match, 2, 3)
        var cursor = NSMaxRange(match.range)
        var ids: [String]? = ["\(prefix)-\(start.number)\(start.suffix)"]
        if start.suffix.first?.isLowercase == true,
           let tail = scan.anchored(ReferencePatterns.requirementSuffixRange, at: cursor) {
            let end = Numbered(number: start.number, suffix: scan.group(1, of: tail) ?? "")
            ids = RangeExpansion.requirements(prefix: prefix, from: start, to: end)
            cursor = NSMaxRange(tail.range)
        } else if let tail = scan.anchored(ReferencePatterns.requirementRange, at: cursor),
                  Self.continuesRange(tail, separator: 1, repeated: 2, of: prefix, in: scan) {
            ids = RangeExpansion.requirements(prefix: prefix, from: start, to: Self.numbered(scan, tail, 3, 4))
            cursor = NSMaxRange(tail.range)
        }
        let items = [ReferencePatterns.requirementCommaItem, ReferencePatterns.requirementSlashItem]
        cursor = Self.readList(from: cursor, items: items, in: scan, into: &ids) { item in
            let first = Self.numbered(scan, item, 1, 2)
            guard scan.group(3, of: item) != nil else { return ["\(prefix)-\(first.number)\(first.suffix)"] }
            return RangeExpansion.requirements(prefix: prefix, from: first, to: Self.numbered(scan, item, 3, 4))
        }
        record(ids, kind: .requirement, span: match.range.location..<cursor, in: scan, into: &result)
        return cursor
    }

    /// Whether a range tail continues the ID before it: a repeated prefix or letter must be the
    /// same one (`TQ-5–TK-10` and `E1–D3` are two IDs), and a bare end must suit its separator.
    private static func continuesRange(
        _ tail: NSTextCheckingResult,
        separator: Int,
        repeated: Int,
        of prefix: String,
        in scan: TextScan
    ) -> Bool {
        if let written = scan.group(repeated, of: tail) {
            return written == prefix
        }
        let end = NSMaxRange(tail.range)
        let endsList = end >= scan.length || scan.anchored(ReferencePatterns.listEnd, at: end) != nil
        return RangeSeparator(scan.group(separator, of: tail) ?? "").allowsBareEnd(endsList: endsList)
    }

    /// The number in group `number` and the suffix in group `suffix` of `match`.
    private static func numbered(
        _ scan: TextScan,
        _ match: NSTextCheckingResult,
        _ number: Int,
        _ suffix: Int
    ) -> Numbered {
        Numbered(number: Int(scan.group(number, of: match) ?? "") ?? 0, suffix: scan.group(suffix, of: match) ?? "")
    }

    // MARK: - Decisions

    private func decision(_ match: NSTextCheckingResult, in scan: TextScan, into result: inout ScanResult) -> Int {
        let letter = scan.group(1, of: match) ?? ""
        let start = Int(scan.group(2, of: match) ?? "") ?? 0
        var cursor = NSMaxRange(match.range)
        var ids: [String]? = ["\(letter)\(start)"]
        if let tail = scan.anchored(ReferencePatterns.decisionRange, at: cursor),
           Self.continuesRange(tail, separator: 1, repeated: 2, of: letter, in: scan),
           let end = scan.group(3, of: tail).flatMap(Int.init) {
            ids = RangeExpansion.decisions(letter: letter, from: start, to: end)
            cursor = NSMaxRange(tail.range)
        }
        let items = [ReferencePatterns.decisionCommaItem, ReferencePatterns.decisionSlashItem]
        cursor = Self.readList(from: cursor, items: items, in: scan, into: &ids) { item in
            let first = Int(scan.group(1, of: item) ?? "") ?? 0
            guard let last = scan.group(2, of: item).flatMap(Int.init) else { return ["\(letter)\(first)"] }
            return RangeExpansion.decisions(letter: letter, from: first, to: last)
        }
        record(ids, kind: .decision, span: match.range.location..<cursor, in: scan, into: &result)
        return cursor
    }

    // MARK: - Sections

    private func section(_ match: NSTextCheckingResult, in scan: TextScan, into result: inout ScanResult) -> Int {
        let mark = scan.group(1, of: match) ?? ""
        let start = scan.group(2, of: match) ?? ""
        var cursor = NSMaxRange(match.range)
        var ids: [String]? = ["§" + start]
        if let tail = scan.anchored(ReferencePatterns.sectionRange, at: cursor), let end = scan.group(2, of: tail) {
            let marked = scan.group(1, of: tail) == "§"
            ids = RangeExpansion.sections(from: start, to: RangeExpansion.sectionEnd(end, after: start, marked: marked))
            cursor = NSMaxRange(tail.range)
        }
        let items: [NSRegularExpression] = switch mark {
        case "§§": [ReferencePatterns.sectionListItem]
        case "§": [ReferencePatterns.sectionBareListItem]
        default: []
        }
        cursor = Self.readList(from: cursor, items: items, in: scan, into: &ids) { item in
            guard let first = scan.group(1, of: item) else { return nil }
            guard let last = scan.group(2, of: item) else { return ["§" + first] }
            let end = RangeExpansion.sectionEnd(last, after: first, marked: false)
            return RangeExpansion.sections(from: first, to: end)
        }
        record(ids, kind: .section, span: match.range.location..<cursor, in: scan, into: &result)
        return cursor
    }

    // MARK: - Lists

    /// Reads list items from `cursor` on, adding each item's IDs (`nil`: malformed) to `ids`, and
    /// returns the offset after the last item. A digit-free parenthetical is crossed only when an
    /// item follows it, so `EX-10 (with a note)` followed by prose ends at EX-10.
    private static func readList(
        from start: Int,
        items: [NSRegularExpression],
        in scan: TextScan,
        into ids: inout [String]?,
        expand: (NSTextCheckingResult) -> [String]?
    ) -> Int {
        func item(at offset: Int) -> NSTextCheckingResult? {
            items.lazy.compactMap { scan.anchored($0, at: offset) }.first
        }
        var cursor = start
        while let next = item(at: cursor) ?? scan.anchored(ReferencePatterns.parenthetical, at: cursor)
            .flatMap({ item(at: NSMaxRange($0.range)) }) {
            let named = expand(next)
            ids = named.flatMap { more in ids.map { $0 + more } }
            cursor = NSMaxRange(next.range)
        }
        return cursor
    }

    // MARK: - Recording

    /// Records `ids` read from `span` (UTF-16 offsets), or the written text as malformed when
    /// `ids` is nil.
    private func record(
        _ ids: [String]?,
        kind: ReferenceKind,
        span: Range<Int>,
        in scan: TextScan,
        into result: inout ScanResult
    ) {
        let written = scan.collapsedText(span)
        guard let ids else {
            result.malformed.append(MalformedRange(written: written, offset: span.lowerBound))
            return
        }
        for id in ids {
            result.references.append(Reference(kind: kind, id: id, written: written, offset: span.lowerBound))
        }
    }
}
