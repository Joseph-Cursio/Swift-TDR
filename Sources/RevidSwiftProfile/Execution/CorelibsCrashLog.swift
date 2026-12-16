import Foundation

/// E112, NO-2: a crashed test's log with the runtime's report after everything the test printed.
struct CorelibsCrashLog {
    /// `Module/File.swift:12: Fatal error: `, which can follow text printed without a line end.
    private static let trapLine = #"([\w+.-]{1,64}/[\w+. -]{1,64}\.swift:\d+: )?Fatal error: "#

    /// The most bytes of a trap's message kept beside the backtrace's ``SwiftBacktraceTrimmer/frameLimit``.
    private static let messageLimit = 1_024

    let lines: [Substring]

    /// After a trap (`signal`), or an error the runtime found itself, one `Fatal error:` line is the process's own.
    init(_ texts: [Substring], programs: Set<String>, signal: Int) {
        let report = CorelibsRuntimeReport(texts, programs: programs)
        let dump = report.dumps.last { $0.isOwn && $0.reports(signal) }
        // Before the test's own dump, after a child's.
        let first = report.dumps.last { dump == nil ? !$0.isOwn : $0.end < dump?.start ?? 0 }.map { $0.end + 1 } ?? 0
        let limit = dump?.heading ?? texts.count
        var moved: Set<Int> = []
        if let dump { moved.formUnion(Set(dump.heading...dump.end).subtracting(dump.printed)) }
        for index in first..<max(first, limit) where Self.isRuntimes(texts[index], hasDump: dump != nil) {
            moved.insert(index)
        }
        let hasTrap = CorelibsOutputEnd.traps.contains(signal) || (signal == CorelibsOutputEnd.abort && dump != nil)
        let trap = hasTrap ? report.traps.last { $0 >= first && $0 < limit } : nil
        if let trap { moved.formUnion(Self.message(from: trap, in: texts, hasDump: dump != nil)) }
        let repairs = dump.flatMap { Self.repairs(of: $0, in: texts) }
        var printed: [Substring] = []
        var own: [Substring] = []
        for (index, text) in texts.enumerated() {
            guard moved.contains(index) else {
                printed.append(text)
                continue
            }
            if let dump, let line = repairs?[index - dump.heading] {
                own += line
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

    /// What stands for lines of a backtrace some of which SwiftPM dropped, by their place in it, so that
    /// ``SwiftBacktraceTrimmer`` can cut it: one with no crashed thread keeps its heading only, and one without
    /// its end gets one.
    private static func repairs(of dump: CorelibsDump, in texts: [Substring]) -> [Int: [Substring]]? {
        guard !dump.isStackTrace, dump.end > dump.heading else { return nil }
        let place = dump.end - dump.heading
        let isCrashedThread: (Substring) -> Bool = { $0.hasPrefix("Thread ") && $0.hasSuffix(" crashed:") }
        guard texts[dump.heading...dump.end].contains(where: isCrashedThread) else {
            let omitted: [Substring] = ["", Substring(SwiftBacktraceTrimmer.omittedRest)]
            return Dictionary(uniqueKeysWithValues: (1...place).map { ($0, $0 == place ? omitted : []) })
        }
        return dump.isWhole ? nil : [place: [texts[dump.end], Substring(SwiftBacktraceTrimmer.dumpEnd)]]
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
            && (next?.contains("*** Signal ") == true || next.map(CorelibsDump.isHeading) == true)
        return trap..<(isWhole ? end : trap + 1)
    }

    /// The signal line and what the backtracer says before its dump.
    private static func isRuntimes(_ text: Substring, hasDump: Bool) -> Bool {
        guard hasDump else { return false }
        return ["*** Signal ", "swift-runtime: failed to "].contains { text.hasPrefix($0) } || text == " done ***"
            || (text.hasPrefix("Signal ") && CorelibsDumpScan.signal(in: text) != nil)
    }
}
