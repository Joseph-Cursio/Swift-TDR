import Foundation
import TDReviewCore

/// `swift test --filter` patterns that select exactly one test (verified on Swift 6.4).
enum SwiftTestFilter {
    /// Swift Testing matches its runner ID, `Module.Suite/Nested/name()/File.swift:l:c`. A test
    /// whose runner ID is known (it came from a reading) is selected by the whole ID, anchored at
    /// both ends, which tells apart same-named tests in different files (ID-3) and overloads in
    /// one file. Otherwise the pattern ends at the name's closing parenthesis.
    static func swiftTesting(_ test: PendingTest) -> String {
        guard hasSourceLocation(test.runnerID) else {
            return swiftTesting(test.key)
        }
        let components = test.runnerID.split(separator: "/", omittingEmptySubsequences: false)
        return "^" + components.map { escape(String($0)) }.joined(separator: "/") + "$"
    }

    /// The prefix pattern for a key: every test with that module, suite path and name. A key's module is
    /// its target's name; the runner's is the module SwiftPM builds it as (E119).
    static func swiftTesting(_ key: TestKey) -> String {
        let path = (key.suitePath + [key.name]).map(escape).joined(separator: "/")
        return "^" + escape(TestModuleNames.module(ofTarget: key.module)) + "\\." + path
    }

    /// XCTest matches `Module.Class/method`, anchored at both ends.
    static func xctest(_ key: TestKey) -> String {
        let type = [TestModuleNames.module(ofTarget: key.module)] + key.suitePath
        return "^" + type.map(escape).joined(separator: "\\.") + "/" + escape(key.name) + "$"
    }

    /// Whether a Swift Testing runner ID ends with its `/File.swift:line:column` component.
    static func hasSourceLocation(_ runnerID: String) -> Bool {
        guard let last = runnerID.split(separator: "/").last else {
            return false
        }
        let parts = last.split(separator: ":")
        return parts.count >= 3 && parts.suffix(2).allSatisfy { Int($0) != nil }
    }

    /// The most bytes one joined pattern may have: well under ARG_MAX, which the environment
    /// shares (M0 finding: a 1.2 MB argument list fails before `swift` runs).
    static let batchLimit = 262_144

    /// EX-2: per-test patterns joined into alternations of at most ``batchLimit`` bytes, in
    /// sorted order: one `--filter` each. Each alternative keeps its own anchors. Never returns
    /// an empty batch: an empty selection gives no batches, so nothing runs.
    static func batches(_ patterns: [String], limit: Int = batchLimit) -> [String] {
        groups(patterns, limit: limit).map { $0.joined(separator: "|") }
    }

    /// The patterns of each of ``batches(_:limit:)``'s batches, in the same order (E104): the
    /// distinct patterns, sorted, cut where the next would take the joined batch past `limit`.
    static func groups(_ patterns: [String], limit: Int = batchLimit) -> [[String]] {
        var groups: [[String]] = []
        var current: [String] = []
        var bytes = 0
        for pattern in Array(Set(patterns)).sorted() {
            let size = pattern.utf8.count
            if !current.isEmpty, bytes + 1 + size > limit {
                groups.append(current)
                current = []
                bytes = 0
            }
            bytes += current.isEmpty ? size : 1 + size
            current.append(pattern)
        }
        if !current.isEmpty {
            groups.append(current)
        }
        return groups
    }

    /// E101: `tests` cut, in order, into runs of consecutive tests whose `pattern`s (`swiftTesting(_:)`),
    /// joined with `|`, fit `limit` bytes, so each chunk's filter is one `--filter` (a
    /// pool of thousands would otherwise pass ARG_MAX). Never returns an empty chunk.
    static func chunks(
        _ tests: [PendingTest],
        limit: Int = batchLimit,
        pattern: (PendingTest) -> String = swiftTesting
    ) -> [[PendingTest]] {
        var chunks: [[PendingTest]] = []
        var current: [PendingTest] = []
        var bytes = 0
        for test in tests {
            let size = pattern(test).utf8.count
            if !current.isEmpty, bytes + 1 + size > limit {
                chunks.append(current)
                current = []
                bytes = 0
            }
            bytes += current.isEmpty ? size : 1 + size
            current.append(test)
        }
        if !current.isEmpty {
            chunks.append(current)
        }
        return chunks
    }

    private static func escape(_ text: String) -> String {
        NSRegularExpression.escapedPattern(for: text)
    }
}
