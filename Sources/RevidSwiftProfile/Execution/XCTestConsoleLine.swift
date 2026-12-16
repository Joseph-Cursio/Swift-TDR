import Foundation

/// One line of `swift test` console output that XCTest readings use (SW-3, E9).
enum XCTestConsoleLine: Hashable, Sendable {
    /// `path:line: error: -[Module.Class method] : message`
    case issue(runnerID: String, path: String, line: Int, message: String)
    /// `error: Process '… -XCTest Module.Class/method …' exited with unexpected signal code N`:
    /// under `--parallel` each XCTest test runs in a process of its own.
    case crash(runnerID: String, line: String)
    /// `Test Case '-[Module.Class method]' started.`
    case started(runnerID: String)
    /// `Test Case '-[Module.Class method]' passed (0.1 seconds).` (or `failed`, `skipped`).
    case finished(runnerID: String)
    /// `Executed 1 test, with 1 failure (1 unexpected) in …`: XCTest counts thrown errors and
    /// exceptions as unexpected, assertion failures as expected.
    case executed(unexpected: Int)
    /// Any other `Test Suite '…'` line.
    case suite

    /// Reads one console line, or `nil` for lines readings ignore. All but an issue start their line here;
    /// ``DarwinConsole`` finds the ones after printed text (E113).
    static func parse(_ text: Substring) -> Self? {
        if text.hasPrefix("Test Case '-["), let close = text.range(of: "]' ") {
            let id = runnerID(fromMethod: text[text.index(text.startIndex, offsetBy: 13)..<close.lowerBound])
            guard let id else { return nil }
            let verdict = text[close.upperBound...]
            if verdict == "started." { return .started(runnerID: id) }
            let ends = ["passed (", "failed (", "skipped ("].contains { verdict.hasPrefix($0) }
            return ends ? .finished(runnerID: id) : nil
        }
        if text.hasPrefix("Test Suite '") {
            return .suite
        }
        let trimmed = text.drop { $0 == " " || $0 == "\t" }
        if trimmed.hasPrefix("Executed "), let open = trimmed.range(of: " unexpected)")?.lowerBound,
           let start = trimmed[..<open].lastIndex(of: "("),
           let count = Int(trimmed[trimmed.index(after: start)..<open]) {
            return .executed(unexpected: count)
        }
        if text.hasPrefix("error: Process '"), text.contains("exited with unexpected signal code"),
           let range = text.range(of: " -XCTest ") {
            let id = text[range.upperBound...].prefix { $0 != " " && $0 != "'" }
            return id.contains("/") ? .crash(runnerID: String(id), line: String(text)) : nil
        }
        return issue(in: text, marker: ": error: -[")
    }

    /// The issue of the test `id` alone: what stands before it on its line may look like another's.
    static func issue(in text: Substring, of id: String) -> Self? {
        guard text.contains(": error: -[") else { return nil }
        return issue(in: text, marker: ": error: -[\(id.replacingOccurrences(of: "/", with: " "))] : ")
    }

    /// `marker` starts with `: error: -[`. The path has whatever was printed before it on the line.
    private static func issue(in text: Substring, marker: String) -> Self? {
        guard let found = text.range(of: marker) else {
            return nil
        }
        let location = text[..<found.lowerBound]
        let rest = text[found.lowerBound...].dropFirst(": error: -[".count)
        guard let colon = location.lastIndex(of: ":"),
              let line = Int(location[location.index(after: colon)...]),
              let close = rest.range(of: "] : "),
              let id = runnerID(fromMethod: rest[..<close.lowerBound]) else {
            return nil
        }
        return .issue(
            runnerID: id, path: String(location[..<colon]), line: line, message: String(rest[close.upperBound...])
        )
    }

    /// The first line of a test process: every `--parallel` process runs one test.
    static func isProcessStart(_ text: Substring) -> Bool {
        selectedTests(text, "started")
    }

    /// The last suite line of a test process that ended by itself.
    static func isProcessEnd(_ text: Substring) -> Bool {
        selectedTests(text, "failed") || selectedTests(text, "passed")
    }

    /// `Test Suite 'Selected tests' <verdict> at 2026-12-15 16:31:46.516.`, after whatever stands before it.
    private static func selectedTests(_ text: Substring, _ verdict: String) -> Bool {
        guard text.hasSuffix("."),
              let line = text.range(of: "Test Suite 'Selected tests' \(verdict) at ", options: .backwards) else {
            return false
        }
        return text[line.upperBound...].allSatisfy { $0.isNumber || "-:. ".contains($0) }
    }

    /// `Module.Class method` → `Module.Class/method`.
    private static func runnerID(fromMethod text: Substring) -> String? {
        let parts = text.split(separator: " ")
        guard parts.count == 2 else {
            return nil
        }
        return "\(parts[0])/\(parts[1])"
    }
}
