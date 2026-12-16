/// The XCTest lines of a `swift test --parallel` console, by runner ID (SW-3, E9).
///
/// Under `--parallel` SwiftPM prints the output of each failing test as one block: the
/// test's `started` line, what it printed (issue lines among it), its `passed` / `failed`
/// line and XCTest's `Executed …` summary. ``DarwinConsole`` tells XCTest's lines from the text around them
/// (E113); Linux's lines get their tests' modules from ``CorelibsConsole`` too (SW-26, E112).
struct ConsoleIndex: Sendable {
    struct Issue: Hashable, Sendable {
        var path: String
        var line: Int
        var message: String
        /// Lines printed after the issue line, up to the next issue or the test's end: the
        /// rest of a multi-line message (or output the test printed after it).
        var continuation: [String] = []

        /// The message with its continuation, blank lines at the end dropped.
        var fullText: String {
            var lines = [message] + continuation
            while lines.last?.isEmpty == true {
                lines.removeLast()
            }
            return lines.joined(separator: "\n")
        }
    }

    private(set) var issues: [String: [Issue]] = [:]
    private(set) var crashes: [String: String] = [:]
    /// Lines printed while each test ran, for a crash's bounded log (NO-2).
    private(set) var logs: [String: [String]] = [:]
    /// Tests whose `started` line has no `passed` / `failed` line after it: their process
    /// ended without a result.
    private(set) var unfinished: Set<String> = []
    /// XCTest's count of unexpected failures (thrown errors, exceptions) for each test.
    private(set) var unexpected: [String: Int] = [:]
    /// Output no test could be given (SW-26).
    private(set) var warnings: [String] = []

    /// `cases` are xUnit's, which name the modules Linux's console leaves out; `root` is the package root.
    init(_ console: String, dialect: XCTestConsoleDialect, cases: [XUnitTestCase], root: String? = nil) {
        // "\r\n" is one Character, and not equal to "\n".
        let texts = console.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" }
        switch dialect {
        case .darwin:
            self.init(DarwinConsole(texts, cases: cases, root: root).lines.map { ($0.text, $0.line) })

        case .corelibs:
            let read = CorelibsConsole(texts, cases: cases, root: root)
            self.init(read.lines.map { ($0.text, $0.line) })
            warnings = read.warnings
        }
    }

    private init(_ lines: some Sequence<(Substring, XCTestConsoleLine?)>) {
        var running: String?
        var lastFinished: String?
        for (text, line) in lines {
            switch line {
            case .started(let id):
                running = id
                unfinished.insert(id)

            case .finished(let id):
                unfinished.remove(id)
                running = nil
                lastFinished = id

            case .executed(let count):
                if let id = lastFinished, unexpected[id] == nil {
                    unexpected[id] = count
                }

            case let .issue(id, path, line, message):
                issues[id, default: []].append(Issue(path: path, line: line, message: message))
                logs[id, default: []].append(String(text))

            case let .crash(id, line):
                crashes[id] = line
                running = nil

            case .suite:
                running = nil

            case nil:
                if let id = running {
                    record(printed: String(text), by: id)
                }
            }
        }
    }

    /// A line `id` printed: part of its log, and of its last issue's message.
    private mutating func record(printed text: String, by id: String) {
        logs[id, default: []].append(text)
        if let last = issues[id]?.indices.last {
            issues[id]?[last].continuation.append(text)
        }
    }

    /// The console has an issue, a crash or an early end for `id`.
    func explains(_ id: String) -> Bool {
        issues[id] != nil || crashes[id] != nil || unfinished.contains(id)
    }

    /// Every test the console printed an issue or crash for.
    var reportedIDs: Set<String> {
        Set(issues.keys).union(crashes.keys)
    }
}
