import Foundation

/// E112: where a Linux console has the Swift runtime's accounts of crashes, all written to stderr: a trap's
/// `Fatal error:` line, the signal line, and the backtrace or, with the backtracer off, a plain stack trace.
///
/// A test's child processes can crash and leave the same lines, so an account is the test process's own only
/// when it names a runner SwiftPM reported a crash of: a backtrace by its main thread, a stack trace by its frames.
struct CorelibsRuntimeReport {
    /// One whole backtrace or stack trace.
    struct Dump: Hashable {
        /// The signal or `Fatal error:` line before it, or its heading.
        var start: Int
        /// `*** Program crashed: …` or `Current stack trace:`.
        var heading: Int
        /// Its last line.
        var end: Int
        var isOwn: Bool
    }

    /// Linux keeps 15 bytes of a thread's name, and the main thread's is its program's.
    private static let threadNameLimit = 15

    let dumps: [Dump]
    /// Lines with a `Fatal error: ` in them, those of a child's account aside.
    let traps: [Int]
    /// `*** Signal N: Backtracing from …` lines, those of a child's account aside.
    let signals: [Int]

    /// `programs` are the runners SwiftPM reported a crash of.
    init(_ lines: [Substring], programs: Set<String>) {
        var found: [Dump] = []
        var trapLines: [Int] = []
        var signalLines: [Int] = []
        var heading: Int?
        var thread: Substring?
        let threads = Set(programs.map(Self.threadName))
        for (index, line) in lines.enumerated() {
            if line.hasPrefix("*** Program crashed: ") {
                (heading, thread) = (index, nil)
            } else if line.contains("*** Signal "), line.contains(": Backtracing from 0x") {
                signalLines.append(index)
            } else if line.contains("Fatal error: ") {
                trapLines.append(index)
            } else if heading != nil, line.hasPrefix("Thread 0 \"") {
                thread = line.dropFirst("Thread 0 \"".count).prefix { $0 != "\"" }
            } else if line == "Current stack trace:" {
                let frames = lines[(index + 1)...].prefix { Self.stackFrame($0) != nil }
                // Printed text came between: the trap's line stands alone.
                guard !frames.isEmpty else { continue }
                found.append(Dump(
                    start: trapLines.last ?? index, heading: index, end: index + frames.count,
                    isOwn: frames.contains { Self.stackFrame($0).map { programs.contains(String($0)) } ?? false }
                ))
            }
            guard let start = heading, line.hasPrefix("Backtrace took ") else { continue }
            let last = found.last?.end ?? -1
            found.append(Dump(
                start: signalLines.last.flatMap { $0 > last ? $0 : nil } ?? start, heading: start, end: index,
                isOwn: thread.map(threads.contains) ?? !programs.isEmpty
            ))
            heading = nil
        }
        dumps = found
        traps = Self.without(found, trapLines)
        signals = Self.without(found, signalLines)
    }

    /// `indices`, which ascend, without those the account they belong to (the next one to end) says are a child's.
    private static func without(_ dumps: [Dump], _ indices: [Int]) -> [Int] {
        var next = dumps.startIndex
        return indices.filter { index in
            while next < dumps.endIndex, dumps[next].end < index { next += 1 }
            return next == dumps.endIndex || dumps[next].isOwn
        }
    }

    /// The binary a `Current stack trace:` line names: `12   ATests.so    0x0000ffff8b417cfc kid(_:) + 0`.
    static func stackFrame(_ line: Substring) -> Substring? {
        let parts = line.split(separator: " ", maxSplits: 3)
        guard parts.count == 4, parts[0].allSatisfy(\.isNumber), parts[2].hasPrefix("0x"), parts[2].count == 18 else {
            return nil
        }
        return parts[1]
    }

    private static func threadName(_ program: String) -> Substring {
        var name = Substring(program)
        while name.utf8.count > threadNameLimit { name.removeLast() }
        return name
    }

    /// The first line at or after `index` that tells of a crash of the test process or the next one.
    func first(from index: Int) -> Int? {
        let starts = dumps.filter(\.isOwn).map(\.start) + traps + signals
        return starts.filter { $0 >= index }.min()
    }
}
