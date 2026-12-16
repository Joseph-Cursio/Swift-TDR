import Foundation

/// E112: one pass over a console's lines that finds the runtime's accounts (``CorelibsRuntimeReport``).
struct CorelibsDumpScan {
    /// A backtrace whose last line has not come yet.
    private struct Open {
        var heading: Int
        /// The main thread's name.
        var thread: Substring?
        /// The program in its list of images.
        var program: Substring?
    }

    /// Linux keeps 15 bytes of a thread's name, and the main thread's is its program's.
    private static let threadNameLimit = 15
    /// How many lines after its heading a stack trace is looked for.
    private static let stackReach = 400

    let lines: [Substring]
    let programs: Set<String>
    private let threads: Set<Substring>
    private(set) var dumps: [CorelibsDump] = []
    private(set) var traps: [Int] = []
    private(set) var signals: [Int] = []
    private var open: Open?

    init(lines: [Substring], programs: Set<String>) {
        self.lines = lines
        self.programs = programs
        threads = Set(programs.map(Self.threadName))
    }

    mutating func read(_ index: Int) {
        let line = lines[index]
        if CorelibsDump.isHeading(line) {
            close(before: index)
            open = Open(heading: index)
        } else if Self.signal(in: line) != nil {
            signals.append(index)
        } else if CorelibsDump.isTrap(line) {
            traps.append(index)
        } else if line.hasSuffix(CorelibsDump.stackHeading) {
            readStack(at: index)
        } else if open != nil {
            readDump(line, at: index)
        }
    }

    private mutating func readDump(_ line: Substring, at index: Int) {
        if line.hasPrefix("Backtrace took ") {
            add(end: index, isWhole: true)
        } else if line.hasPrefix("Thread 0 \"") {
            open?.thread = line.dropFirst("Thread 0 \"".count).prefix { $0 != "\"" }
        } else if open?.program == nil, line.hasPrefix("0x") {
            open?.program = Self.program(in: line)
        }
    }

    /// Ends a backtrace whose last line SwiftPM dropped: it goes as far as its lines do, and at most to the
    /// next account.
    mutating func close(before limit: Int) {
        guard let open else { return }
        let accounts = [traps, signals].map { $0.reversed().prefix { $0 > open.heading }.last }
        let stop = accounts.compactMap(\.self).min() ?? limit
        let last = lines[open.heading..<max(stop, open.heading + 1)].lastIndex(where: Self.isDumpLine)
        add(end: last ?? open.heading, isWhole: false)
    }

    private mutating func add(end: Int, isWhole: Bool) {
        guard let dump = open else { return }
        let previous = dumps.last?.end ?? -1
        let line = signals.last { $0 < dump.heading }.flatMap { $0 > previous ? $0 : nil }
        dumps.append(CorelibsDump(
            start: line ?? dump.heading, heading: dump.heading, end: end, isOwn: isOwn(dump),
            signal: line.flatMap { Self.signal(in: lines[$0]) }, isWhole: isWhole
        ))
        open = nil
    }

    private func isOwn(_ dump: Open) -> Bool {
        dump.program.map { programs.contains(String($0)) } ?? dump.thread.map(threads.contains) ?? !programs.isEmpty
    }

    private mutating func readStack(at index: Int) {
        var binaries: [Substring] = []
        var isRuntimesError = false
        var end = index
        var printed: [Int] = []
        // Printed text can land in the middle; the frames' numbers tell that they go on after it.
        for next in lines.indices[(index + 1)...].prefix(Self.stackReach) {
            let line = lines[next]
            if let binary = Self.binary(ofFrame: binaries.count, in: line) {
                // A trap's second frame is the standard library's function that reports it.
                if binaries.count == 1 {
                    isRuntimesError = binary == "libswiftCore.so" && !line.contains(" _swift_stdlib_report")
                }
                binaries.append(binary)
                end = next
            } else if CorelibsDump.isTrap(line) || line.hasSuffix(CorelibsDump.stackHeading)
                        || CorelibsConsoleLine.isProcessEnd(line) {
                break
            } else {
                printed.append(next)
            }
        }
        // No frame at all: the trap's line stands alone.
        guard !binaries.isEmpty else { return }
        // Cut short before it named a program, it says nothing of whose it is.
        let named = binaries.filter { !Self.isLibrary($0) }
        dumps.append(CorelibsDump(
            start: traps.last ?? index, heading: index, end: end,
            isOwn: named.isEmpty ? !programs.isEmpty : named.contains { programs.contains(String($0)) },
            isStackTrace: true, isRuntimesError: isRuntimesError, printed: printed.filter { $0 < end }
        ))
    }

    /// The binary that frame `number` of a stack trace names, as in
    /// `12   ATests.so    0x0000ffff8b417cfc kid(_:) + 0`, which can follow printed text.
    private static func binary(ofFrame number: Int, in line: Substring) -> Substring? {
        guard line.contains(" 0x"),
              let frame = line.range(of: "[0-9]+ +[^ ]+ +0x[0-9a-f]{16} ", options: .regularExpression) else {
            return nil
        }
        let words = line[frame].split(separator: " ")
        return words[0].hasSuffix(String(number)) ? words[1] : nil
    }

    /// `5` in `*** Signal 5: Backtracing from 0xffff9320d824... done ***`, which can follow printed text; other
    /// text can also part it from its `*** `.
    static func signal(in line: Substring) -> Int? {
        guard line.contains(": Backtracing from 0x"), let end = line.range(of: ": Backtracing from 0x"),
              let start = line[..<end.lowerBound].range(of: "Signal ", options: .backwards) else {
            return nil
        }
        return Int(line[start.upperBound..<end.lowerBound])
    }

    /// The program an image's line names: `0x…–0x… 7461f9d6 T-test-runner  /b/T-test-runner`.
    private static func program(in line: Substring) -> Substring? {
        guard let slash = line.range(of: " /"), let name = line.split(separator: "/").last, !isLibrary(name) else {
            return nil
        }
        // Not when printed text has landed on the line.
        let before = line[..<slash.lowerBound].reversed().drop { $0 == " " }
        return before.starts(with: name.reversed()) ? name : nil
    }

    private static func isLibrary(_ binary: Substring) -> Bool {
        binary.hasSuffix(".so") || binary.contains(".so.")
    }

    private static func isDumpLine(_ line: Substring) -> Bool {
        if line.contains("0x") { return line.range(of: "0x[0-9a-f]{16}", options: .regularExpression) != nil }
        return CorelibsDump.isHeading(line) || line.hasPrefix("Thread ") || line.hasPrefix("Registers:")
            || line.hasPrefix("Images")
    }

    private static func threadName(_ program: String) -> Substring {
        var name = Substring(program)
        while name.utf8.count > threadNameLimit { name.removeLast() }
        return name
    }
}
