import Foundation

/// E112, NO-2: a crashed test's log with the runtime's report after everything the test printed.
struct CorelibsCrashLog {
    /// `Module/File.swift:12: Fatal error: `, which can follow text printed without a line end.
    private static let trapLine = #"([\w+.-]{1,64}/[\w+. -]{1,64}\.swift:\d+: )?Fatal error: "#

    /// The most bytes of a trap's message kept beside the backtrace's ``SwiftBacktraceTrimmer/frameLimit``.
    private static let messageLimit = 1_024

    let lines: [Substring]

    /// `isTrap`: the process died of a trap, so one `Fatal error:` line is its own.
    init(_ texts: [Substring], programs: Set<String>, isTrap: Bool) {
        let report = CorelibsRuntimeReport(texts, programs: programs)
        let dump = report.dumps.last(where: \.isOwn)
        // Before the test's own dump, after a child's.
        let first = report.dumps.last { dump == nil ? !$0.isOwn : $0.end < dump?.start ?? 0 }.map { $0.end + 1 } ?? 0
        let limit = dump?.heading ?? texts.count
        var moved: Set<Int> = []
        if let dump { moved.formUnion(dump.heading...dump.end) }
        for index in first..<max(first, limit) where Self.isRuntimes(texts[index], hasDump: dump != nil) {
            moved.insert(index)
        }
        let trap = isTrap ? report.traps.last { $0 >= first && $0 < limit } : nil
        if let trap { moved.formUnion(Self.message(from: trap, in: texts, hasDump: dump != nil)) }
        var printed: [Substring] = []
        var own: [Substring] = []
        for (index, text) in texts.enumerated() {
            guard moved.contains(index) else {
                printed.append(text)
                continue
            }
            guard index == trap, let range = text.range(of: Self.trapLine, options: .regularExpression) else {
                own.append(text)
                continue
            }
            if range.lowerBound > text.startIndex { printed.append(text[..<range.lowerBound]) }
            own.append(text[range.lowerBound...])
        }
        lines = Self.trimmed(printed) + Self.trimmed(own)
    }

    /// Without the empty lines around it, which come and go with the order of the two streams.
    private static func trimmed(_ lines: [Substring]) -> [Substring] {
        guard let last = lines.lastIndex(where: { !$0.isEmpty }) else { return [] }
        return Array(lines[...last].drop(while: \.isEmpty))
    }

    /// The trap's line, and the lines of its message after it: those up to the signal line, unless they are
    /// so many that the test must have printed them.
    private static func message(from trap: Int, in texts: [Substring], hasDump: Bool) -> Range<Int> {
        let end = texts[trap...].firstIndex(of: "") ?? texts.count
        let next = texts[end...].first { !$0.isEmpty && !$0.hasPrefix("swift-runtime: ") }
        let length = texts[trap..<end].reduce(0) { $0 + $1.utf8.count + 1 }
        let isWhole = hasDump && length <= messageLimit
            && (next?.contains("*** Signal ") == true || next?.hasPrefix("*** Program crashed: ") == true)
        return trap..<(isWhole ? end : trap + 1)
    }

    /// The signal line and what the backtracer says before its dump.
    private static func isRuntimes(_ text: Substring, hasDump: Bool) -> Bool {
        guard hasDump else { return false }
        return text.hasPrefix("*** Signal ") || text == " done ***" || text.hasPrefix("swift-runtime: failed to ")
    }
}
