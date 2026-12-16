/// E112: where one test process's output ends in the lines up to the next process's first one.
///
/// SwiftPM prints each output whole and an empty line after it. What follows is the next process's stderr,
/// which reached SwiftPM before that process's stdout did.
struct CorelibsOutputEnd {
    /// The signals the runtime reports before the process dies; a `SIGKILL` leaves nothing.
    private static let reported: Set = [4, 5, 6, 7, 8, 11]
    /// A trap's, which print `Fatal error:` whether or not a backtrace follows: `SIGILL` and `SIGTRAP`.
    static let traps: Set = [4, 5]

    let lines: [Substring]
    /// The lines before this one stood before the process's first line.
    let earlyCount: Int
    /// The line after the test's `started` line.
    let started: Int
    /// The test's last line.
    let finished: Int?
    let report: CorelibsRuntimeReport
    /// The signal SwiftPM says ended the process; `nil` when it says none did.
    let signal: Int?

    /// The `Test Suite 'Selected tests' failed at` line of a process that ended by itself.
    var processEnd: Int? {
        lines[(finished ?? started)...].firstIndex(where: CorelibsConsoleLine.isProcessEnd)
    }

    /// The index after the output's last line.
    var index: Int {
        // Only an output's own end has the backtrace's empty line and then SwiftPM's.
        if lines.count >= earlyCount + 3, isEndOfDump(lines.count - 3) { return lines.count }
        if let processEnd {
            let next = processEnd + 2
            // Anything but SwiftPM's empty line is what the process wrote to stderr, read late.
            return next < lines.count && lines[next].isEmpty ? next + 1 : lastBlank(before: report.first(from: next))
        }
        let own = report.dumps.filter(\.isOwn)
        if own.contains(where: { $0.end < earlyCount }) {
            return lastBlank(before: report.first(from: earlyCount))
        }
        guard let signal, Self.reported.contains(signal) else {
            // It left no report, so any here is the next process's.
            return lastBlank(before: report.first(from: earlyCount))
        }
        if let dump = own.last(where: { isEndOfDump($0.end) }) { return dump.end + 3 }
        // Its own report comes first; a second one is the next process's.
        let last = own.first?.end ?? (Self.traps.contains(signal) ? report.traps.first : nil)
        return lastBlank(before: report.first(from: max(last.map { $0 + 1 } ?? 0, earlyCount)))
    }

    /// A dump ends with an empty line of its own: only with SwiftPM's after it is it an output's last text.
    private func isEndOfDump(_ index: Int) -> Bool {
        lines[index].hasPrefix("Backtrace took ") && index + 2 < lines.count
            && lines[index + 1].isEmpty && lines[index + 2].isEmpty
    }

    /// After the last empty line before `limit`. A guess where the next process's early stderr has empty
    /// lines of its own.
    private func lastBlank(before limit: Int?) -> Int {
        let end = limit ?? lines.count
        guard end > started else { return end }
        return lines[started..<end].lastIndex(of: "").map { $0 + 1 } ?? end
    }
}
