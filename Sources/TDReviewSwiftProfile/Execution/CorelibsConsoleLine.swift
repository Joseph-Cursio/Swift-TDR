import Foundation

/// SW-26, E112: what swift-corelibs-xctest and SwiftPM write on one line of a Linux console.
///
/// XCTest writes to stdout, and a test may write to either stream without ending its line, so any of
/// these can follow other text on its line. XCTest's lines name no module (`Class.method`), so their
/// IDs are bare (`Class/method`); SwiftPM's crash line has the full `Module.Class/method`.
enum CorelibsConsoleLine {
    enum MarkKind { case started, finished }

    /// `Test Case 'Class.method' started at <date>`, or its `passed` / `failed` / `skipped` line.
    struct Mark: Hashable {
        var kind: MarkKind
        var id: String
        /// Its last line says it passed.
        var passed = false
        /// What stands before it on its line.
        var prefix: Substring
    }

    struct Issue: Hashable {
        /// The path, with whatever was printed before it on the line.
        var path: Substring
        var line: Int
        var message: String
    }

    struct Crash: Hashable {
        var id: String
        /// The test runner's file name.
        var program: String
        var signal: Int
        /// The crash line alone.
        var text: String
        var range: Range<Substring.Index>
    }

    /// XCTest's count of a process's failures; thrown errors are the unexpected ones.
    struct Counts: Hashable {
        var failures: Int
        var unexpected: Int
    }

    static func mark(in text: Substring) -> Mark? {
        guard let open = text.range(of: "Test Case '", options: .backwards),
              let close = text[open.upperBound...].range(of: "' "),
              let id = bareID(text[open.upperBound..<close.lowerBound]) else {
            return nil
        }
        let verdict = text[close.upperBound...]
        if verdict.hasPrefix("started at ") {
            return isTimestamp(verdict.dropFirst("started at ".count))
                ? Mark(kind: .started, id: id, prefix: text[..<open.lowerBound]) : nil
        }
        let ends = ["passed (", "failed (", "skipped ("].contains { verdict.hasPrefix($0) }
        return ends && verdict.hasSuffix(" seconds)")
            ? Mark(kind: .finished, id: id, passed: verdict.hasPrefix("passed ("), prefix: text[..<open.lowerBound])
            : nil
    }

    /// Where the first line of a test process starts in `text`: every `--parallel` process runs one test.
    static func processStart(in text: Substring) -> Substring.Index? {
        guard let start = text.range(of: "Test Suite 'Selected tests' started at ", options: .backwards),
              isTimestamp(text[start.upperBound...]) else {
            return nil
        }
        return start.lowerBound
    }

    /// `Test Suite 'Class' started at <date>`, or its `passed` / `failed` line.
    struct Suite: Hashable {
        var name: Substring
        var isStart: Bool
        /// What stands before it on its line.
        var prefix: Substring
    }

    static func suite(in text: Substring) -> Suite? {
        guard let open = text.range(of: "Test Suite '", options: .backwards),
              let close = text[open.upperBound...].range(of: "' ") else {
            return nil
        }
        let words = text[close.upperBound...].split(separator: " ", maxSplits: 2)
        guard words.count == 3, ["started", "passed", "failed"].contains(words[0]), words[1] == "at",
              isTimestamp(words[2]) else {
            return nil
        }
        return Suite(
            name: text[open.upperBound..<close.lowerBound], isStart: words[0] == "started",
            prefix: text[..<open.lowerBound]
        )
    }

    /// `<path>:<line>: error: Class.method : <message>`, for the test `id` only.
    static func issue(in text: Substring, of id: String) -> Issue? {
        guard text.contains(": error: ") else { return nil }
        let name = id.replacingOccurrences(of: "/", with: ".")
        guard let marker = text.range(of: ": error: \(name) : ") else { return nil }
        let location = text[..<marker.lowerBound]
        guard let colon = location.lastIndex(of: ":"),
              let line = Int(location[location.index(after: colon)...]) else {
            return nil
        }
        return Issue(path: location[..<colon], line: line, message: String(text[marker.upperBound...]))
    }

    /// `error: Process '<runner> Module.Class/method' exited with unexpected signal code N`. Any other
    /// arguments mean another command, such as a Swift Testing run.
    static func crash(in text: Substring) -> Crash? {
        guard let open = text.range(of: "error: Process '", options: .backwards),
              let end = text[open.upperBound...].range(of: "' exited with unexpected signal code ") else {
            return nil
        }
        let command = text[open.upperBound..<end.lowerBound]
        let digits = text[end.upperBound...].prefix(while: \.isNumber)
        guard let signal = Int(digits), !command.contains(" --"), let space = command.lastIndex(of: " ") else {
            return nil
        }
        let id = command[command.index(after: space)...]
        let parts = id.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].contains("."), !parts[0].hasPrefix("."), !parts[1].isEmpty else {
            return nil
        }
        let range = open.lowerBound..<digits.endIndex
        let program = command[..<space].split(separator: "/").last.map(String.init) ?? ""
        return Crash(id: String(id), program: program, signal: signal, text: String(text[range]), range: range)
    }

    /// The last line of a test process that ended by itself: XCTest's `Executed` line for the whole process
    /// follows it.
    static func isProcessEnd(_ text: Substring) -> Bool {
        guard text.contains("Test Suite 'Selected tests' "), let suite = suite(in: text) else { return false }
        return suite.name == "Selected tests" && !suite.isStart
    }

    /// `\t Executed 1 test, with 2 failures (1 unexpected) in …`
    static func counts(in text: Substring) -> Counts? {
        guard text.hasPrefix("\t Executed "), let close = text.range(of: " unexpected) in ", options: .backwards),
              let open = text[..<close.lowerBound].range(of: " (", options: .backwards),
              let unexpected = Int(text[open.upperBound..<close.lowerBound]) else {
            return nil
        }
        // "with 1 test skipped and 2 failures"
        let words = text[..<open.lowerBound].split(separator: " ")
        guard let word = words.last, word.hasPrefix("failure"), words.count > 1,
              let failures = Int(words[words.count - 2]) else {
            return nil
        }
        return Counts(failures: failures, unexpected: unexpected)
    }

    /// `Class.method` → `Class/method`.
    private static func bareID(_ text: Substring) -> String? {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, !text.contains(" "), !parts.contains(where: \.isEmpty) else { return nil }
        return "\(parts.dropLast().joined(separator: "."))/\(parts[parts.count - 1])"
    }

    /// `2026-12-15 22:07:01.459`
    private static func isTimestamp(_ text: Substring) -> Bool {
        text.contains(":") && text.allSatisfy { $0.isNumber || "-:. ".contains($0) }
    }
}
