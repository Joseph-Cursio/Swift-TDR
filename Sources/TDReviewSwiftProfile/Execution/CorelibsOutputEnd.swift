/// E112: where one test process's output ends in the lines up to the next process's first one.
///
/// SwiftPM prints each output whole and an empty line after it. What follows is the next process's stderr,
/// which reached SwiftPM before that process's stdout did.
struct CorelibsOutputEnd {
    /// The signals the runtime reports before the process dies; a `SIGKILL` leaves nothing.
    private static let reported: Set = [4, 5, 6, 7, 8, 11]
    /// A trap's, which print `Fatal error:` whether or not a backtrace follows: `SIGILL` and `SIGTRAP`.
    static let traps: Set = [4, 5]
    /// `SIGABRT`.
    static let abort = 6

    let lines: [Substring]
    /// The lines before this one stood before the process's first line.
    let earlyCount: Int
    /// XCTest's last line in the output, whose line end is its own. So the line after it is the output's too:
    /// more of it, or SwiftPM's empty line.
    let last: Int
    /// The test's own last line.
    let finished: Int?
    /// XCTest's closing summary was printed, so the process ended by itself unless `signal` says otherwise.
    let isComplete: Bool
    let report: CorelibsRuntimeReport
    /// The signal SwiftPM says ended the process; `nil` when it says none did.
    let signal: Int?

    /// The index after the output's last line.
    var index: Int {
        // Only an output's own end has the backtrace's empty line and then SwiftPM's.
        if lines.count >= earlyCount + 3, isEndOfDump(lines.count - 3) { return lines.count }
        let isClosed = isComplete && last + 1 < lines.count && lines[last + 1].isEmpty
        guard let signal, Self.reported.contains(signal) else {
            // It left no report, so any here is the next process's. Anything but SwiftPM's empty line after the
            // summary is what the process wrote late.
            if isClosed { return last + 2 }
            return lastBlank(after: last, before: report.first(from: last + 2))
        }
        let own = report.dumps.filter { $0.isOwn && $0.reports(signal) }
        // One before the test's last line ends nothing: the test may have printed it. One before a closing summary
        // does, since that can be the next process's, whose first lines SwiftPM dropped.
        if !own.contains(where: { $0.end < earlyCount }),
           let dump = own.last(where: { $0.end > finished ?? -1 && isEndOfDump($0.end) }) {
            return dump.end + 3
        }
        // Its own report comes first; a second one is the next process's.
        let end = report.end(of: signal)
        if isClosed, let end, end <= last { return last + 2 }
        let next = report.first(from: max(end.map { $0 + 1 } ?? 0, last + 2))
        // With the backtracer off an overflow leaves nothing, so a trap here may be the next process's after all.
        let isCertain = end.map { end in report.signals.contains { $0 <= end } } ?? false
        return lastBlank(after: isCertain ? max(end ?? 0, last) : last, before: next)
    }

    /// A dump ends with an empty line of its own: only with SwiftPM's after it is it an output's last text.
    private func isEndOfDump(_ index: Int) -> Bool {
        lines[index].hasPrefix("Backtrace took ") && index + 2 < lines.count
            && lines[index + 1].isEmpty && lines[index + 2].isEmpty
    }

    /// After the last empty line between line `index` and `limit`. A guess where the next process's early stderr
    /// has empty lines of its own.
    private func lastBlank(after index: Int, before limit: Int?) -> Int {
        let end = limit ?? lines.count
        guard end > index + 1 else { return end }
        return lines[(index + 1)..<end].lastIndex(of: "").map { $0 + 1 } ?? end
    }
}
