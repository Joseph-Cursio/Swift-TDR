/// CL-7, E44: the line diff of a production file, base → head, computed in process.
///
/// Textbook Myers O(ND) over whole lines (``MyersPath``), after the common prefix and suffix
/// are set aside. No git configuration is involved, so the hunks depend on the two texts alone
/// (NFR-1). Within each run of changes the deletions come before the insertions, as a unified
/// diff prints them.
public enum LineDiff {
    /// E44: how many unchanged lines may separate two changes of one hunk, as `git diff -U3`
    /// shows them (three lines of context on each side).
    public static let defaultMergeGap = 6

    /// The lines of `text`, split at line feeds (a carriage return stays in its line). A final
    /// line feed ends the last line rather than starting an empty one; `""` has no lines.
    public static func lines(of text: String) -> [String] {
        var lines = text.unicodeScalars
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { String(String.UnicodeScalarView($0)) }
        if lines.last?.isEmpty == true {
            lines.removeLast()
        }
        return lines
    }

    /// The edits that turn `old` into `new`: a shortest edit script, deletions before insertions
    /// within each run of changes, with every line numbered on both sides.
    public static func edits(old: [String], new: [String]) -> [LineEdit] {
        // Keyed by the line's UTF-8 bytes: String equality is canonical equivalence, so an
        // NFC → NFD edit would otherwise read as no change (E44 compares the texts exactly).
        var ids: [[UInt8]: Int] = [:]
        func intern(_ line: String) -> Int {
            let bytes = Array(line.utf8)
            if let id = ids[bytes] {
                return id
            }
            let id = ids.count
            ids[bytes] = id
            return id
        }
        let oldIDs = old.map(intern)
        let newIDs = new.map(intern)

        var prefix = 0
        while prefix < oldIDs.count, prefix < newIDs.count, oldIDs[prefix] == newIDs[prefix] {
            prefix += 1
        }
        var suffix = 0
        while suffix < oldIDs.count - prefix, suffix < newIDs.count - prefix,
              oldIDs[oldIDs.count - 1 - suffix] == newIDs[newIDs.count - 1 - suffix] {
            suffix += 1
        }
        let box = MyersPath.Box(
            left: prefix, top: prefix, right: oldIDs.count - suffix, bottom: newIDs.count - suffix
        )
        let middle = MyersPath(old: oldIDs, new: newIDs).edits(in: box)
        let kinds = Array(repeating: LineEdit.Kind.equal, count: prefix)
            + deletionsFirst(middle)
            + Array(repeating: LineEdit.Kind.equal, count: suffix)
        return numbered(kinds)
    }

    /// E44: the hunks of `edits`. Two runs of changes separated by `mergeGap` or fewer unchanged
    /// lines are one hunk.
    public static func hunks(_ edits: [LineEdit], mergeGap: Int = defaultMergeGap) -> [LineHunk] {
        var hunks: [LineHunk] = []
        var current: LineHunk?
        var unchangedRun = 0
        var index = 0
        while index < edits.count {
            guard edits[index].kind != .equal else {
                unchangedRun += 1
                index += 1
                continue
            }
            var end = index
            while end < edits.count, edits[end].kind != .equal {
                end += 1
            }
            let run = changeRun(edits[index..<end])
            if var open = current, unchangedRun <= mergeGap {
                open.append(run)
                current = open
            } else {
                current.map { hunks.append($0) }
                current = run
            }
            unchangedRun = 0
            index = end
        }
        current.map { hunks.append($0) }
        return hunks
    }

    /// One run of changes as a hunk of its own.
    private static func changeRun(_ edits: ArraySlice<LineEdit>) -> LineHunk {
        let first = edits[edits.startIndex]
        let run = LineRun(
            oldBefore: first.oldLine - 1,
            newBefore: first.newLine - 1,
            deletedCount: edits.count { $0.kind == .delete },
            addedCount: edits.count { $0.kind == .insert }
        )
        return LineHunk(
            deletedLines: run.deleted.map { [$0] } ?? [],
            addedLines: run.added.map { [$0] } ?? [],
            oldInsertionPoints: run.deleted == nil ? [run.oldBefore] : [],
            newInsertionPoints: run.added == nil ? [run.newBefore] : [],
            runs: [run]
        )
    }

    /// Each run of changes with its deletions moved before its insertions.
    private static func deletionsFirst(_ kinds: [LineEdit.Kind]) -> [LineEdit.Kind] {
        var result: [LineEdit.Kind] = []
        var deletions = 0
        var insertions = 0
        func flush() {
            result += Array(repeating: .delete, count: deletions) + Array(repeating: .insert, count: insertions)
            deletions = 0
            insertions = 0
        }
        for kind in kinds {
            switch kind {
            case .equal:
                flush()
                result.append(.equal)

            case .delete:
                deletions += 1

            case .insert:
                insertions += 1
            }
        }
        flush()
        return result
    }

    /// The steps with their old and new line numbers.
    private static func numbered(_ kinds: [LineEdit.Kind]) -> [LineEdit] {
        var oldLine = 1
        var newLine = 1
        return kinds.map { kind in
            let edit = LineEdit(kind: kind, oldLine: oldLine, newLine: newLine)
            if kind != .insert {
                oldLine += 1
            }
            if kind != .delete {
                newLine += 1
            }
            return edit
        }
    }
}
