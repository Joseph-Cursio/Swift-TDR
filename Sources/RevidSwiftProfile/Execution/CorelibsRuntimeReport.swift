import Foundation

/// E112: where a Linux console has the Swift runtime's accounts of crashes, all written to stderr: a trap's
/// `Fatal error:` line, the signal line, and the backtrace or, with the backtracer off, a plain stack trace.
///
/// A test's child processes can crash and leave the same lines, so an account is the test process's own only
/// when it names a runner SwiftPM reported a crash of (``CorelibsDump/isOwn``).
struct CorelibsRuntimeReport {
    let dumps: [CorelibsDump]
    /// Lines with a `Fatal error: ` in them, those of a child's account aside.
    let traps: [Int]
    /// `*** Signal N: Backtracing from …` lines, those of a child's account aside.
    let signals: [Int]

    /// `programs` are the runners SwiftPM reported a crash of.
    init(_ lines: [Substring], programs: Set<String>) {
        var scan = CorelibsDumpScan(lines: lines, programs: programs)
        for index in lines.indices { scan.read(index) }
        scan.close(before: lines.count)
        dumps = scan.dumps
        traps = Self.without(scan.dumps, scan.traps)
        signals = Self.without(scan.dumps, scan.signals)
    }

    /// `indices`, which ascend, without those the account they belong to (the next one to end) says are a child's.
    private static func without(_ dumps: [CorelibsDump], _ indices: [Int]) -> [Int] {
        var next = dumps.startIndex
        return indices.filter { index in
            while next < dumps.endIndex, dumps[next].end < index { next += 1 }
            return next == dumps.endIndex || dumps[next].isOwn
        }
    }

    /// The first line at or after `index` that tells of a crash of the test process or the next one.
    func first(from index: Int) -> Int? {
        let starts = dumps.filter(\.isOwn).map(\.start) + traps + signals
        return starts.filter { $0 >= index }.min()
    }

    /// The last line of what the runtime wrote of a process that died of `signal`, the first to crash here;
    /// `nil` when it wrote nothing.
    func end(of signal: Int) -> Int? {
        if let dump = dumps.first(where: { $0.isOwn && $0.reports(signal) }) { return dump.end }
        // SwiftPM dropped its backtrace, or the backtracer is off.
        guard CorelibsOutputEnd.traps.contains(signal) else { return signals.first }
        guard let trap = traps.first else { return nil }
        guard let line = signals.first(where: { $0 > trap }) else { return trap }
        return traps.dropFirst().first.map { $0 < line } ?? false ? trap : line
    }
}
