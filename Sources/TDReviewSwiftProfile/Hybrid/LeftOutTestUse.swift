import TDReviewCore

/// E145: whether an error of a later round is there only because repair left a test out. Such an error is TD-Review's
/// own doing, so it must not count against the code it is in.
enum LeftOutTestUse {
    /// The files whose left-out tests other code needs, going by `errors`: one names a left-out test, in its message
    /// or on its line (an `override` of the test, a list of tests, a `#selector`), or is in the same file and outside
    /// the tests that are left. Saying so of an error that was there anyway costs only the finer repair.
    /// An error in another target, by `target`, never does. `line` gives the text of a line of a file as the build read
    /// it.
    static func files(
        needing leftOut: [String: Set<LineSpan>],
        tests: [String: [RepairTest]],
        errors: [BuildError],
        target: (String) -> String?,
        line: (String, Int) -> String
    ) -> Set<String> {
        Set(leftOut.filter { file, spans in
            let (gone, kept) = (tests[file] ?? []).reduce(into: ([RepairTest](), [RepairTest]())) { parts, test in
                if spans.contains(test.span) { parts.0.append(test) } else { parts.1.append(test) }
            }
            return errors.contains { error in
                guard target(error.path) == target(file) else { return false }
                if error.path == file, TestRemoval.holders(of: [error.line], in: kept) == nil { return true }
                let source = line(error.path, error.line)
                return gone.contains { test in
                    names(test.functionName, in: error.message) || uses(test.functionName, in: source)
                }
            }
        }.keys)
    }

    /// Whether the line of code names the function or overrides it; another test of that name does neither.
    private static func uses(_ name: String, in source: String) -> Bool {
        names("override", in: source)
            ? names(name, in: source)
            : names(name, in: source.replacing("func \(name)", with: "func"))
    }

    /// Whether `name` stands in `text` as a whole word.
    static func names(_ name: String, in text: String) -> Bool {
        guard !name.isEmpty else { return false }
        func continuesName(_ character: Character?) -> Bool {
            character.map { $0.isLetter || $0.isNumber || $0 == "_" } ?? false
        }
        return text.ranges(of: name).contains { range in
            let before = range.lowerBound > text.startIndex ? text[text.index(before: range.lowerBound)] : nil
            let after = range.upperBound < text.endIndex ? text[range.upperBound] : nil
            return !continuesName(before) && !continuesName(after)
        }
    }
}
