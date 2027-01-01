import Foundation
@testable import TDReviewSwiftProfile

/// E124: a Swift Testing run of the probe whose test processes ended as given, put together from the captures' lines.
struct OwnTestingStream {
    enum State {
        /// Its run ended.
        case ended
        /// Its tests started, and none ended.
        case hung
        /// It listed its tests, and its run did not start.
        case listing
        /// It listed no test, and its run ended.
        case empty
    }

    /// One test process.
    enum Process {
        /// Built with swift-testing 0.99.0, which writes version 0. Its two tests are OwnTests'.
        case own(State, module: String = "OwnTests")
        /// PlainTests, of the toolchain's library.
        case plain(State)
        /// Of the toolchain's library, without a test.
        case empty
    }

    var processes: [Process]
    var exit: Int32
    var stopped: Bool
    /// Another process refused the version asked for (6.3.2).
    var refuses: Bool
    /// Names to spell otherwise in the stream.
    var renames: [String: String] = [:]

    init(_ processes: [Process] = [], exit: Int32? = nil, stopped: Bool = false, refuses: Bool = false) {
        self.processes = processes
        self.exit = exit ?? (stopped ? 1 : 0)
        self.stopped = stopped
        self.refuses = refuses
    }

    /// The finished run. With no process that wrote, it left no stream.
    func invocation(in directory: String) throws -> Invocation {
        let capture = OwnTestingCaptures.root.appendingPathComponent("Captures/swift-6.4.4/mixed-0.99.0.jsonl")
        let lines = try String(contentsOf: capture, encoding: .utf8).split(separator: "\n")
            .map(OwnTestingCaptures.Line.init)
        var stream = processes.map { Self.lines(of: $0, in: lines) }.joined()
        for (name, other) in renames {
            stream = stream.replacingOccurrences(of: name, with: other)
        }
        return try OwnTestingCaptures.invocation(
            stream: processes.isEmpty ? nil : stream,
            console: refuses ? "Event stream version 6.4 is experimental. Use it.\n" : "", exit: exit, in: directory,
            timedOut: stopped
        )
    }

    private static func lines(of process: Process, in lines: [OwnTestingCaptures.Line]) -> String {
        switch process {
        case let .own(state, module):
            text(lines.filter(\.isOwn), state).replacingOccurrences(of: "OwnTests", with: module)

        case .plain(let state):
            text(plainProcess(lines), state)

        case .empty:
            text(plainProcess(lines), .empty)
        }
    }

    /// PlainTests' tests with one readable process's start and end around their events.
    private static func plainProcess(_ lines: [OwnTestingCaptures.Line]) -> [OwnTestingCaptures.Line] {
        let read = lines.filter { !$0.isOwn }
        let listed = read.filter { $0.isPlain && $0.has("function", "suite") }
        let events = read.filter { $0.isPlain && !$0.has("function", "suite") }
        let bounds = [read.first { $0.has("runStarted") }, read.first { $0.has("runEnded") }].compactMap(\.self)
        return listed + bounds.prefix(1) + events + bounds.suffix(1)
    }

    private static func text(_ lines: [OwnTestingCaptures.Line], _ state: State) -> String {
        let kept = lines.filter { line in
            switch state {
            case .ended: true
            case .hung: !line.has("testEnded", "testCaseEnded", "issueRecorded", "runEnded")
            case .listing: line.has("function", "suite")
            case .empty: line.has("runStarted", "runEnded")
            }
        }
        return kept.map { $0.text + "\n" }.joined()
    }
}
