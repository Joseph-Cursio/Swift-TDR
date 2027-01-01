/// SW-3, E9, E113: the lines of a macOS `swift test --parallel` console, each with what XCTest or SwiftPM
/// says on it.
///
/// XCTest writes to stderr. Text a test wrote before it without ending its line stands in front of XCTest's
/// own on the same line, so XCTest's lines are found anywhere on a line and that text is kept as printed. In
/// return a running test is believed only about itself: up to its last line, whatever else looks like XCTest's
/// is text it printed.
struct DarwinConsole {
    /// SwiftPM's crash lines, then the rest in order; `nil` for what is not XCTest's.
    private(set) var lines: [(text: Substring, line: XCTestConsoleLine?)] = []

    private let paths: XCTestIssuePath
    /// The tests xUnit has a failure of: the only ones whose output SwiftPM prints.
    private let failing: Set<String>
    private let texts: [Substring]
    /// How many lines say that a test started.
    private var starts: [String: Int] = [:]
    /// Every line that says a test ended.
    private var ends: [String: [Int]] = [:]
    /// For each line, the next one from there that starts a process.
    private var nextProcess: [Int] = []
    /// For each line, the first one of another process's test from there (``isOutput(of:)``).
    private var nextOutput: [Int] = []
    /// The tests whose last line was read: each has one output.
    private var ended: Set<String> = []
    /// The last test that started, while nothing says it ended.
    private var open: String?

    /// `root` is the package root as the runner spells it.
    init(_ console: [Substring], cases: [XUnitTestCase], root: String?) {
        paths = XCTestIssuePath(root: root, cases: cases)
        failing = Set(cases.filter { !$0.failureMessages.isEmpty }.map(\.runnerID))
        // SwiftPM writes its crash lines while the tests run, before any output.
        var rest: [Substring] = []
        for text in console {
            if case let crash? = XCTestConsoleLine.parse(text), case .crash = crash {
                lines.append((text, crash))
            } else {
                rest.append(text)
            }
        }
        texts = rest
        for (index, text) in texts.enumerated() {
            guard let mark = XCTestConsoleMark(text) else { continue }
            switch mark.kind {
            case .started: starts[mark.id, default: 0] += 1
            case .finished: ends[mark.id, default: []].append(index)
            }
        }
        findNextProcesses()
        read()
    }

    private mutating func findNextProcesses() {
        nextProcess = Array(repeating: .max, count: texts.count + 1)
        nextOutput = nextProcess
        var output = Int.max
        for index in texts.indices.reversed() {
            let isStart = XCTestConsoleLine.isProcessStart(texts[index])
            nextProcess[index] = isStart ? index : nextProcess[index + 1]
            nextOutput[index] = isStart ? output : nextOutput[index + 1]
            if let mark = XCTestConsoleMark(texts[index]), mark.kind == .started, isOutput(of: mark.id) {
                output = index
            }
        }
    }

    /// The only line that says `id` started is its output's: no test printed a copy.
    private func isOutput(of id: String) -> Bool {
        failing.contains(id) && starts[id] == 1
    }

    /// SwiftPM printed `id`'s output without its first line (E112).
    private func lostFirstLine(_ id: String) -> Bool {
        failing.contains(id) && starts[id] == nil
    }

    private mutating func read() {
        var index = 0
        while index < texts.count {
            let text = texts[index]
            guard let mark = XCTestConsoleMark(text), mark.kind == .started, !ended.contains(mark.id),
                  open == nil || isOutput(of: mark.id) else {
                addOutsideOutput(index)
                index += 1
                continue
            }
            lines.append((text, .started(runnerID: mark.id)))
            open = mark.id
            index += 1
            guard let end = end(of: mark.id, from: index) else { continue }
            for line in texts[index..<end] { addOutput(line, of: mark.id) }
            addEnd(texts[end])
            ended.insert(mark.id)
            index = end + 1
        }
    }

    /// Where `id`, which started just before `first`, says it ended; `nil` when it did not. Another failing
    /// test's output in between means its process died, unless `id` printed a copy of that output.
    private func end(of id: String, from first: Int) -> Int? {
        let own = (ends[id] ?? []).filter { $0 >= first && !isIssue(texts[$0], of: id) }
        guard let end = own.first, end < nextOutput[first] else { return nil }
        // The first can be that of a process the test ran, such as the same test again.
        return own.last { $0 < nextProcess[end] }
    }

    /// The message of an issue can end like a test's line.
    private func isIssue(_ text: Substring, of id: String) -> Bool {
        XCTestConsoleLine.issue(in: text, of: id) != nil
    }

    /// A line between a test's first and last: an issue of its own, or text it printed.
    private mutating func addOutput(_ text: Substring, of id: String) {
        if let issue = XCTestConsoleLine.issue(in: text, of: id) {
            add(issue, text)
        } else {
            lines.append((text, nil))
        }
    }

    /// A line of no test that ends by itself: of one whose process died, or between two outputs.
    private mutating func addOutsideOutput(_ index: Int) {
        let text = texts[index]
        if let open, let issue = XCTestConsoleLine.issue(in: text, of: open) {
            add(issue, text)
        } else if case let issue? = XCTestConsoleLine.parse(text), case .issue(let id, _, _, _) = issue {
            addOutsideIssue(issue, of: id, text)
        } else if let mark = XCTestConsoleMark(text) {
            // Every other test's last line is found from its first one, so this is a copy.
            if lostFirstLine(mark.id) { addEnd(text) } else { lines.append((text, nil)) }
        } else if XCTestConsoleLine.isProcessStart(text) {
            open = nil
            lines.append((text, .suite))
        } else if isProcessEnd(index) {
            // The process ended by itself, so SwiftPM dropped the test's last line (E112).
            if let open { lines.append(("", .finished(runnerID: open))) }
            open = nil
            lines.append((text, .suite))
        } else if let line = XCTestConsoleLine.parse(text) {
            add(line, text)
        } else {
            lines.append((text, nil))
        }
    }

    /// An issue of a test other than the one that died, which may have printed it.
    private mutating func addOutsideIssue(_ issue: XCTestConsoleLine, of id: String, _ text: Substring) {
        if lostFirstLine(id) {
            open = nil
        } else if open != nil {
            lines.append((text, nil))
            return
        }
        add(issue, text)
    }

    /// XCTest's closing suite line has its counts on the next one; a printed copy of the line alone does not.
    private func isProcessEnd(_ index: Int) -> Bool {
        guard XCTestConsoleLine.isProcessEnd(texts[index]), index + 1 < texts.count,
              case .executed = XCTestConsoleLine.parse(texts[index + 1]) else {
            return false
        }
        return true
    }

    /// A test's last line, after what it printed on it.
    private mutating func addEnd(_ text: Substring) {
        guard let mark = XCTestConsoleMark(text) else { return }
        if !mark.prefix.isEmpty { lines.append((mark.prefix, nil)) }
        lines.append((text[mark.prefix.endIndex...], .finished(runnerID: mark.id)))
        open = nil
    }

    private mutating func add(_ line: XCTestConsoleLine, _ text: Substring) {
        guard case let .issue(id, path, number, message) = line else {
            lines.append((text, line))
            return
        }
        let (printed, place) = paths.split(path)
        if !printed.isEmpty { lines.append((Substring(printed), nil)) }
        lines.append((
            text.dropFirst(printed.count), .issue(runnerID: id, path: place, line: number, message: message)
        ))
    }
}
