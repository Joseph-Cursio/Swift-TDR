/// E112: SwiftPM's crash lines, taken out of a Linux console.
///
/// SwiftPM writes one when a process ends, which can be in the middle of another test's output. There, only a
/// line that names a failing test is SwiftPM's; any other is one the test printed. That the named test's own
/// output tells of no crash says nothing: a signal at its exit can leave no report.
struct CorelibsCrashLines {
    /// The console without them.
    private(set) var rest: [Substring] = []
    /// In the console's order.
    private(set) var crashes: [CorelibsConsoleLine.Crash] = []

    init(_ console: [Substring], failures: [XUnitTestCase]) {
        guard console.contains(where: { $0.contains("error: Process '") }) else {
            rest = console
            return
        }
        let failing = Set(failures.map(\.runnerID))
        // The text crash lines interrupted, which goes on after them.
        var cut: [Substring] = []
        var isInOutput = false
        for text in console {
            if text.contains("error: Process '"), let crash = CorelibsConsoleLine.crash(in: text),
               !isInOutput || failing.contains(crash.id) {
                crashes.append(crash)
                cut += [text[..<crash.range.lowerBound], text[crash.range.upperBound...]].filter { !$0.isEmpty }
                continue
            }
            let line = cut.isEmpty ? text : Substring(cut.joined() + text)
            cut = []
            isInOutput = isInOutput || CorelibsConsoleLine.processStart(in: line) != nil
            rest.append(line)
        }
        if !cut.isEmpty { rest.append(Substring(cut.joined())) }
    }
}
