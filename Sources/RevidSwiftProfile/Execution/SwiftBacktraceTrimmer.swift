import Foundation

/// NO-2, E112: the Swift runtime's crash backtrace (on by default on Linux) cut to the crashed thread.
///
/// The runtime prints the crashed thread first, then every other thread, the registers and the loaded
/// images: 8 KB and more after the frames that matter, so a log kept by its tail
/// (``CellResult/boundedLog(_:)``) would lose both them and the `Fatal error:` line. Addresses and
/// thread numbers differ from run to run and are blanked (NFR-1).
///
/// Only a whole dump is cut: its heading, a crashed thread and its `Backtrace took` line, in that order.
/// A test may print lines that look like one of them, and those stay as they are. Where there is no dump only
/// addresses change: those of the signal line, a heading, a failed cast, a destroyed `unowned` reference and an
/// exclusivity violation, and those of the frames of a `Current stack trace:`, which the runtime prints with
/// its backtracer off.
enum SwiftBacktraceTrimmer {
    /// A dump's lines: the heading, the crashed thread's heading, the first line after its frames, and the end.
    private struct Dump {
        var heading: Int
        var crashedThread: Int
        var rest: Int
        var end: Int
    }

    /// The most bytes of the crashed thread's frames kept, so that what the test printed before
    /// the crash still fits in ``CellResult/logLimit``.
    static let frameLimit = 2_048
    private static let signalOpening = ": Backtracing from 0x"
    private static let castOpening = "Could not cast value of type '"
    private static let unownedOpening = "unowned reference but object 0x"
    private static let accessOpening = "Simultaneous accesses to 0x"
    /// How a dump's last line starts.
    static let dumpEnd = "Backtrace took "
    static let omittedFrames = "[further frames omitted]"
    static let omittedRest = "[other threads, registers and images omitted]"

    static func trim(_ text: String) -> String {
        let openings = [
            "*** Program crashed: ", "*** Swift runtime failure: ", CorelibsDump.stackHeading,
            signalOpening, castOpening, unownedOpening, accessOpening,
        ]
        guard openings.contains(where: text.contains) else { return text }
        let lines = text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" }.map(String.init)
        return trim(lines).joined(separator: "\n")
    }

    static func trim(_ lines: [String]) -> [String] {
        let dumps = dumps(in: lines)
        var kept: [String] = []
        var next = 0
        for dump in dumps {
            kept += outside(lines[next..<dump.heading], hasDump: true)
            kept += lines[dump.heading..<dump.crashedThread].map(blanked)
            kept += frames(lines[dump.crashedThread..<dump.rest])
            kept.append(omittedRest)
            kept += lines[dump.rest..<dump.end].compactMap(foreign)
            next = dump.end + 1
        }
        return kept + outside(lines[next...], hasDump: !dumps.isEmpty)
    }

    private static func dumps(in lines: [String]) -> [Dump] {
        var dumps: [Dump] = []
        var heading: Int?
        var thread: Int?
        var rest: Int?
        for (index, line) in lines.enumerated() {
            if CorelibsDump.isHeading(line), line.hasSuffix(" ***") {
                (heading, thread, rest) = (index, nil, nil)
            } else if heading != nil, thread == nil, line.hasPrefix("Thread "), line.hasSuffix(" crashed:") {
                thread = index
            } else if thread != nil, rest == nil, startsRest(line) {
                rest = index
            }
            if let start = heading, let crashed = thread, let after = rest, line.hasPrefix(dumpEnd) {
                dumps.append(Dump(heading: start, crashedThread: crashed, rest: after, end: index))
                (heading, thread, rest) = (nil, nil, nil)
            }
        }
        return dumps
    }

    /// The text around the dumps, or all of it when there is none: the trap's own lines, what the runtime says
    /// before a dump, and what the test printed.
    private static func outside(_ lines: ArraySlice<String>, hasDump: Bool) -> [String] {
        var kept: [String] = []
        // Printed text can cut a stack trace in two, and a log can hold the second part first.
        let hasAccess = lines.contains { $0.contains(accessOpening) }
        let hasStack = hasAccess || lines.contains { $0.hasSuffix(CorelibsDump.stackHeading) }
        for line in lines {
            if hasDump, line.hasPrefix("swift-runtime: failed to suspend thread ") {
                // The backtracer says this as often as it happens to retry.
                continue
            }
            if line == " done ***", let last = kept.last, last.hasSuffix("..."), isSignalLine(last) {
                // XCTest's line landed in the middle of it.
                kept[kept.count - 1] = last + line
                continue
            }
            let isAlwaysRuntimes = isSignalLine(line) || isFailedCast(line) || CorelibsDump.isHeading(line)
                || line.contains(unownedOpening)
            let isRuntimes = isAlwaysRuntimes || (hasDump && isRuntimeReport(line)) || (hasStack && hasStackFrame(line))
                || (hasAccess && isAccess(line))
            kept.append(isRuntimes ? blanked(line) : line)
        }
        return kept
    }

    /// `*** Signal 5: Backtracing from 0x…...`, which can follow text printed without a line end.
    private static func isSignalLine(_ line: String) -> Bool {
        line.contains(signalOpening) && line.contains("Signal ")
    }

    /// `Could not cast value of type 'Swift.String' (0xffffa6ccf240) to 'Swift.Int' (0xffffa6cd1750).`
    private static func isFailedCast(_ line: String) -> Bool {
        line.contains(castOpening) && line.contains("' (0x")
    }

    /// An exclusivity violation's report, of which printed text can part ` T.so`f() + 68 (0xffff8c37c3e0).`.
    private static func isAccess(_ line: String) -> Bool {
        line.contains(accessOpening) || line.contains("Previous access (")
            || line.range(of: " \\(0x[0-9a-f]+\\)\\.$", options: .regularExpression) != nil
    }

    /// The signal line, or the lines of a stack.
    private static func isRuntimeReport(_ line: String) -> Bool {
        line.hasPrefix("*** Signal ")
            || line.range(of: "^[0-9]+ +[^ ]+ +0x[0-9a-f]{16} ", options: .regularExpression) != nil
    }

    /// A frame of a plain stack trace, also right after printed text.
    private static func hasStackFrame(_ line: String) -> Bool {
        line.range(of: "[0-9] +[^ ]+ +0x[0-9a-f]{16} ", options: .regularExpression) != nil
    }

    private static func frames(_ lines: ArraySlice<String>) -> [String] {
        var kept: [String] = []
        var bytes = 0
        for line in lines {
            let frame = blanked(line)
            bytes += frame.utf8.count + 1
            guard bytes <= frameLimit else { return kept + [omittedFrames] }
            kept.append(frame)
        }
        return kept
    }

    /// What is not the dump's in its omitted part: SwiftPM's crash line, or another trap's message.
    private static func foreign(_ line: String) -> String? {
        if let crash = line.range(of: "error: Process '") {
            return String(line[crash.lowerBound...])
        }
        return CorelibsDump.isTrap(line) ? line : nil
    }

    /// Another thread's header, the registers, the images or the end.
    private static func startsRest(_ line: String) -> Bool {
        if line.hasPrefix("Thread ") {
            return line.hasSuffix(":") && !line.hasSuffix(" crashed:")
        }
        return ["Registers:", "Images", dumpEnd].contains { line.hasPrefix($0) }
    }

    /// Without addresses, a near-null one aside (it says which field was read), and without the number
    /// of a thread other than the main one.
    private static func blanked(_ line: String) -> String {
        line.replacingOccurrences(of: "0x0*[1-9a-f][0-9a-f]{4,}", with: "0x…", options: .regularExpression)
            .replacingOccurrences(of: "^Thread [1-9][0-9]*", with: "Thread …", options: .regularExpression)
    }
}
