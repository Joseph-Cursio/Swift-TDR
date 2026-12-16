import Foundation

/// SW-26, E112: what one test process printed, as `swift test --parallel` shows it on Linux.
///
/// SwiftPM prints a failing test's output as one block, but it reads the process's two streams
/// separately, so what the process wrote to stderr (a trap's `Fatal error:` line, a backtrace) can stand
/// before the line its stdout starts with, right after the previous block (``CorelibsOutputEnd``).
struct CorelibsProcessOutput {
    typealias Entry = (text: Substring, line: XCTestConsoleLine?)

    /// SwiftPM's crash lines: the runners they name, and each signal by the test's bare ID and by its class.
    struct Crashes {
        var programs: Set<String> = []
        var signals: [String: Int] = [:]
        var suiteSignals: [Substring: Int] = [:]
    }

    /// The bare ID (`Class/method`) of the one test the process ran; `nil` when no line says it started.
    private(set) var test: String?
    /// The process printed XCTest's closing summary: it ended by itself, not in a crash.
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
    private let crashes: Crashes
    /// The test's class, from its suite's first line.
    private let suite: Substring?
    private var started: Int?
    private var finished: Int?

    /// What its lines say of the test it ran.
    var name: CorelibsOwners.Name {
        test.map { .test($0) } ?? suite.map { .suite(String($0)) } ?? .unknown
    }

    /// The test's last line was printed.
    var hasFinished: Bool { finished != nil }
    /// The test's `started` line was printed.
    var hasStarted: Bool { started != nil }

    private init(lines: [Substring], earlyCount: Int, crashes: Crashes) {
        self.lines = lines
        self.earlyCount = earlyCount
        self.crashes = crashes
        suite = lines.dropFirst(earlyCount + 1).first.flatMap(CorelibsConsoleLine.suiteStart)
    }

    /// The processes of `console`, in order.
    static func processes(in console: [Substring], crashes: Crashes) -> [Self] {
        let outputs = console[..<closingNote(console)]
        let marks = outputs.map { $0.contains("Test Case '") ? CorelibsConsoleLine.mark(in: $0) : nil }
        let order = CorelibsMarkOrder(marks)
        // The first block is what SwiftPM printed before any output.
        var blocks: [(early: [Substring], lines: [Substring])] = [([], [])]
        var running: String?
        var ended = true
        for (index, text) in outputs.enumerated() {
            if let start = text.contains("Test Suite '") ? CorelibsConsoleLine.processStart(in: text) : nil,
               ended || running.map({ !order.finishes($0, after: index) }) ?? true {
                blocks.append((start > text.startIndex ? [text[..<start]] : [], [text[start...]]))
                running = nil
                ended = false
                continue
            }
            blocks[blocks.count - 1].lines.append(text)
            guard let mark = marks[index], !ended else { continue }
            if running == nil, mark.kind == .started {
                running = mark.id
            } else if mark.kind == .finished, mark.id == running {
                ended = true
            }
        }
        return split(blocks, crashes: crashes)
    }

    /// Gives each block's text after the end of its process to the next one.
    private static func split(_ blocks: [(early: [Substring], lines: [Substring])], crashes: Crashes) -> [Self] {
        var processes: [Self] = []
        var tail = blocks[0].lines.suffix(from: preambleEnd(blocks[0].lines))
        for block in blocks.dropFirst() {
            tail = takeHeadless(&processes, from: tail, crashes: crashes)
            let early = tail + block.early
            var process = Self(lines: early + block.lines, earlyCount: early.count, crashes: crashes)
            process.read()
            tail = process.cut()
            processes.append(process)
        }
        // Nothing starts after the last output, so what is left is its own.
        tail = takeHeadless(&processes, from: tail, crashes: crashes)
        processes.indices.last.map { processes[$0].append(tail) }
        return processes
    }

    /// Takes the outputs out of `text` whose first lines SwiftPM dropped: each still has its closing summary.
    private static func takeHeadless(
        _ processes: inout [Self], from text: ArraySlice<Substring>, crashes: Crashes
    ) -> ArraySlice<Substring> {
        var rest = text
        while rest.contains(where: CorelibsConsoleLine.isProcessEnd) {
            var process = Self(lines: Array(rest), earlyCount: 0, crashes: crashes)
            process.read()
            let tail = process.cut()
            processes.append(process)
            guard tail.count < rest.count else { return [] }
            rest = tail
        }
        return rest
    }

    /// Where SwiftPM's note of the targets that failed starts, after the last output.
    private static func closingNote(_ lines: [Substring]) -> Int {
        guard let note = lines.lastIndex(of: "Note: Some test targets reported failures:"),
              lines[(note + 1)...].allSatisfy({ $0.isEmpty || $0.hasPrefix("  - ") }) else {
            return lines.count
        }
        return note
    }

    /// After SwiftPM's last progress line.
    private static func preambleEnd(_ lines: [Substring]) -> Int {
        let last = lines.lastIndex { $0.hasPrefix("[") && $0.contains("] Testing ") }
        return last.map { $0 + 1 } ?? lines.count
    }

    /// The log of a process `signal` ended, by SwiftPM's crash line: what it printed, then the runtime's
    /// report. Stderr can reach SwiftPM before or after stdout, so the order in the console varies from run
    /// to run (NFR-1), and a long print would push the report out of a log kept by its tail (NO-2).
    func crashLog(signal: Int) -> [Substring] {
        let texts = entries.filter { !$0.line.isFinish }.map(\.text) + late
        let isTrap = CorelibsOutputEnd.traps.contains(signal)
        return CorelibsCrashLog(texts, programs: crashes.programs, isTrap: isTrap).lines
    }

    /// Reads the output as `id`'s, for one whose `started` line is missing.
    mutating func assume(_ id: String) {
        if test == nil { read(as: id) }
    }

    /// Drops the lines after the process's end, and gives them.
    private mutating func cut() -> ArraySlice<Substring> {
        let end = CorelibsOutputEnd(
            lines: lines, earlyCount: earlyCount, started: started ?? earlyCount, finished: finished,
            report: CorelibsRuntimeReport(lines, programs: crashes.programs),
            signal: test.map { crashes.signals[$0] } ?? suite.flatMap { crashes.suiteSignals[$0] }
        ).index
        let tail = lines.suffix(from: end)
        if !tail.isEmpty {
            lines.removeLast(tail.count)
            read()
        }
        return tail
    }

    private mutating func append(_ tail: ArraySlice<Substring>) {
        guard !tail.isEmpty else { return }
        lines += tail
        read()
    }

    /// Reads ``lines`` into ``entries``: between the test's `started` line and its end only its own issues
    /// and its own last line are XCTest's word; everything else the test printed.
    private mutating func read(as known: String? = nil) {
        (test, started, finished, counts, entries, late) = (known, nil, nil, nil, [], [])
        for (index, text) in lines.enumerated() {
            let mark = index >= earlyCount && text.contains("Test Case '") ? CorelibsConsoleLine.mark(in: text) : nil
            if let mark, mark.kind == .started, started == nil, test == nil || mark.id == test {
                (test, started) = (mark.id, index)
                add(printed: mark.prefix)
            } else if finished != nil {
                if !Self.isSuiteLine(text) { late.append(text) }
            } else if let test, index >= earlyCount {
                read(text, mark: mark, of: test, at: index)
            } else if index < earlyCount || !Self.isSuiteLine(text) {
                entries.append((text, nil))
            }
        }
        let end = lines[(finished ?? started ?? earlyCount)...].firstIndex(where: CorelibsConsoleLine.isProcessEnd)
        isComplete = end != nil
        counts = end.flatMap { $0 + 1 < lines.count ? CorelibsConsoleLine.counts(in: lines[$0 + 1]) : nil }
    }

    private mutating func read(_ text: Substring, mark: CorelibsConsoleLine.Mark?, of test: String, at index: Int) {
        if let mark, mark.kind == .finished, mark.id == test {
            add(printed: mark.prefix)
            entries.append((text, .finished(runnerID: test)))
            finished = index
        } else if let issue = CorelibsConsoleLine.issue(in: text, of: test) {
            entries.append((text, .issue(
                runnerID: test, path: String(issue.path), line: issue.line, message: issue.message
            )))
        } else if started != nil || !Self.isSuiteLine(text) {
            entries.append((text, nil))
        }
    }

    private mutating func add(printed text: Substring) {
        if !text.isEmpty { entries.append((text, nil)) }
    }

    private static func isSuiteLine(_ text: Substring) -> Bool {
        text.hasPrefix("Test Suite '") || CorelibsConsoleLine.counts(in: text) != nil
    }
}

private extension XCTestConsoleLine? {
    var isFinish: Bool {
        if case .finished = self { true } else { false }
    }
}
