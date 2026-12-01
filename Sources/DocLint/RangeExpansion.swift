/// Expands written ranges into the IDs they name. A range that runs backwards, or names more
/// than `maximumSpan` IDs, is malformed (`nil`).
enum RangeExpansion {
    /// The most IDs one range may name; a longer one is a typo, not a range.
    static let maximumSpan = 100

    /// `EX-1–6` gives EX-1 ... EX-6; `SW-1a–SW-3` gives SW-1a, SW-2, SW-3 (the endpoints keep
    /// their suffixes, numbers between them are bare); `UC-5a–d` gives UC-5a ... UC-5d.
    static func requirements(prefix: String, from start: Numbered, to end: Numbered) -> [String]? {
        if start.number == end.number {
            return suffixes(from: start.suffix, to: end.suffix)?.map { "\(prefix)-\(start.number)\($0)" }
        }
        guard start.number < end.number, end.number - start.number < maximumSpan else { return nil }
        let middle = (start.number + 1)..<end.number
        return ["\(prefix)-\(start.number)\(start.suffix)"]
            + middle.map { "\(prefix)-\($0)" }
            + ["\(prefix)-\(end.number)\(end.suffix)"]
    }

    /// `E13–E62` gives E13 ... E62.
    static func decisions(letter: String, from start: Int, to end: Int) -> [String]? {
        guard start <= end, end - start < maximumSpan else { return nil }
        return (start...end).map { "\(letter)\($0)" }
    }

    /// `§7.6–§7.8` gives §7.6, §7.7, §7.8 and `§§1–11` gives §1 ... §11: paths of one depth under
    /// one parent expand along their last number. Other pairs (`§6.3–7.1`) name their endpoints.
    static func sections(from start: String, to end: String) -> [String]? {
        let first = start.split(separator: ".")
        let last = end.split(separator: ".")
        guard first.count == last.count,
              first.dropLast() == last.dropLast(),
              let low = first.last.flatMap({ Int($0) }),
              let high = last.last.flatMap({ Int($0) }) else {
            return ["§" + start, "§" + end]
        }
        guard low <= high, high - low < maximumSpan else { return nil }
        let parent = first.dropLast().map { $0 + "." }.joined()
        return (low...high).map { "§\(parent)\($0)" }
    }

    /// The full path a range's end names. A bare end shallower than its start stays under the
    /// start's parent (`§12.8–10` ends at §12.10, `§A.1–3` at §A.3); an end written with its own
    /// `§`, or as deep as the start, is taken as written.
    static func sectionEnd(_ end: String, after start: String, marked: Bool) -> String {
        let first = start.split(separator: ".")
        let last = end.split(separator: ".")
        guard !marked, last.count < first.count, last.allSatisfy({ Int($0) != nil }) else { return end }
        return (first.prefix(first.count - last.count) + last).joined(separator: ".")
    }

    /// `a`...`d` for a suffix range; an empty pair is the bare ID once.
    private static func suffixes(from start: String, to end: String) -> [String]? {
        if start.isEmpty, end.isEmpty { return [""] }
        guard let low = start.unicodeScalars.first?.value,
              let high = end.unicodeScalars.first?.value,
              start.count == 1, end.count == 1, low <= high else { return nil }
        return (low...high).compactMap { Unicode.Scalar($0).map { String(Character($0)) } }
    }
}
