import Foundation

/// SW-26, E112: what one test process printed, as `swift test --parallel` shows it on Linux.
///
/// SwiftPM prints a failing test's output as one block, but it reads the process's two streams
/// separately, so what the process wrote to stderr (a trap's `Fatal error:` line, a backtrace) can stand
/// before the line its stdout starts with, right after the previous block (``CorelibsOutputEnd``).
struct CorelibsProcessOutput {
    typealias Entry = (text: Substring, line: XCTestConsoleLine?)

    /// The bare ID (`Class/method`) of the one test the process ran; `nil` when no line says it started.
    private(set) var test: String?
    /// The process printed XCTest's closing summary: it ended by itself, not in a crash before that.
    private(set) var isComplete = false
    /// What that summary counted; `nil` when it was not printed.
    private(set) var counts: CorelibsConsoleLine.Counts?
    /// Everything else the process printed, XCTest's own lines for `test` aside, in order.
    private(set) var entries: [Entry] = []
    /// What it printed after the test's last line: a trap in `class func tearDown`.
    private(set) var late: [Substring] = []

    private var lines: [Substring]
    /// The part of ``lines`` that stood before the process's first line.
    private let earlyCount: Int
    /// The runners SwiftPM reported a crash of.
    private let programs: Set<String>
    /// The test's class, from its suite's first line.
    private var suite: Substring?
    private var started: Int?
    private var finished: Int?
    /// XCTest's last line.
    private var last = 0

    /// What its lines say of the test it ran.
    var name: CorelibsOwners.Name {
        test.map { .test($0) } ?? suite.map { .suite(String($0)) } ?? .unknown
    }

    /// The test's last line was printed.
    var hasFinished: Bool { finished != nil }
    /// The test's `started` line was printed.
    var hasStarted: Bool { started != nil }

    init(lines: [Substring], earlyCount: Int, programs: Set<String>) {
        self.lines = lines
        self.earlyCount = earlyCount
        self.programs = programs
        read()
    }

    /// The log of a process `signal` ended, by SwiftPM's crash line: what it printed, then the runtime's
    /// report. Stderr can reach SwiftPM before or after stdout, so the order in the console varies from run
    /// to run (NFR-1), and a long print would push the report out of a log kept by its tail (NO-2).
    func crashLog(signal: Int) -> [Substring] {
        let texts = entries.filter { !$0.line.isFinish }.map(\.text) + late
        return CorelibsCrashLog(texts, programs: programs, signal: signal).lines
    }

    /// Reads the output as `id`'s, for one whose `started` line is missing.
    mutating func assume(_ id: String) {
        if test == nil { read(as: id) }
    }

    /// Drops the lines after the end of the process, which `signal` ended if SwiftPM says so, and gives them.
    mutating func cut(signal: Int?) -> ArraySlice<Substring> {
        let end = CorelibsOutputEnd(
            lines: lines, earlyCount: earlyCount, last: last, finished: finished,
            isComplete: isComplete, report: CorelibsRuntimeReport(lines, programs: programs), signal: signal
        ).index
        let tail = lines.suffix(from: end)
        if !tail.isEmpty {
            lines.removeLast(tail.count)
            read()
        }
        return tail
    }

    mutating func append(_ tail: ArraySlice<Substring>) {
        guard !tail.isEmpty else { return }
        lines += tail
        read()
    }

    /// Reads ``lines`` into ``entries``: between the test's `started` line and its end only its own issues
    /// and its own last line are XCTest's word; everything else the test printed.
    private mutating func read(as known: String? = nil) {
        (test, suite, started, finished, entries, late) = (known, nil, nil, nil, [], [])
        last = earlyCount
        for (index, text) in lines.enumerated() {
            let mark = index >= earlyCount && text.contains("Test Case '") ? CorelibsConsoleLine.mark(in: text) : nil
            if let mark, mark.kind == .started, started == nil, test == nil || mark.id == test {
                (test, started, last) = (mark.id, index, index)
                add(printed: mark.prefix)
            } else if finished != nil {
                late += Self.printed(text)
            } else if index < earlyCount {
                entries.append((text, nil))
            } else if let test {
                read(text, mark: mark, of: test, at: index)
            } else {
                readSuite(text, at: index)
            }
        }
        readSummary()
    }

    private mutating func readSummary() {
        let end = lines[min(last, lines.count)...].firstIndex(where: CorelibsConsoleLine.isProcessEnd)
        isComplete = end != nil
        counts = end.flatMap { $0 + 1 < lines.count ? CorelibsConsoleLine.counts(in: lines[$0 + 1]) : nil }
        if let end { last = counts == nil ? end : end + 1 }
    }

    /// A line before the test's `started` line.
    private mutating func readSuite(_ text: Substring, at index: Int) {
        if suite == nil, index > earlyCount, text.contains("Test Suite '"),
           let line = CorelibsConsoleLine.suite(in: text), line.isStart {
            (suite, last) = (line.name, index)
        }
        entries += Self.printed(text).map { ($0, nil) }
    }

    private mutating func read(_ text: Substring, mark: CorelibsConsoleLine.Mark?, of test: String, at index: Int) {
        if let mark, mark.kind == .finished, mark.id == test {
            add(printed: mark.prefix)
            entries.append((text, .finished(runnerID: test)))
            (finished, last) = (index, index)
        } else if let issue = CorelibsConsoleLine.issue(in: text, of: test) {
            entries.append((text, .issue(
                runnerID: test, path: String(issue.path), line: issue.line, message: issue.message
            )))
        } else if started != nil {
            entries.append((text, nil))
        } else {
            readSuite(text, at: index)
        }
    }

    private mutating func add(printed text: Substring) {
        if !text.isEmpty { entries.append((text, nil)) }
    }

    /// `text` without a suite's line: nothing when that is all of it.
    private static func printed(_ text: Substring) -> [Substring] {
        if text.hasPrefix("Test Suite '") || CorelibsConsoleLine.counts(in: text) != nil { return [] }
        guard text.contains("Test Suite '"), let line = CorelibsConsoleLine.suite(in: text) else { return [text] }
        return [line.prefix]
    }
}

private extension XCTestConsoleLine? {
    var isFinish: Bool {
        if case .finished = self { true } else { false }
    }
}
