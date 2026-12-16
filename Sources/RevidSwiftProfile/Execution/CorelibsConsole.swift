/// SW-26, E112: the lines of a Linux `swift test --parallel` console, each with the runner ID xUnit
/// gives its test.
///
/// XCTest's lines on Linux name no module, so each output is matched to one of xUnit's failures by its
/// place among the others (``CorelibsOwners``).
struct CorelibsConsole {
    /// Each test's `started` line, then everything its process printed; `nil` for what is not XCTest's.
    private(set) var lines: [(text: Substring, line: XCTestConsoleLine?)] = []
    /// Outputs that could not be given to a test, and outputs with lines missing.
    private(set) var warnings: [String] = []

    private let paths: CorelibsIssuePath
    /// SwiftPM's crash lines, by runner ID.
    private var crashes: [String: CorelibsConsoleLine.Crash] = [:]

    /// `root` is the package root as the runner spells it.
    init(_ console: [Substring], cases: [XUnitTestCase], root: String?) {
        let failures = cases.filter { !$0.failureMessages.isEmpty }
        paths = CorelibsIssuePath(root: root, cases: cases)
        let taken = CorelibsCrashLines(console, failures: failures)
        let found = CorelibsAttribution(taken, failures: failures)
        for crash in taken.crashes {
            lines.append((Substring(crash.text), .crash(runnerID: crash.id, line: crash.text)))
            crashes[crash.id] = crash
        }
        let listed = Set(cases.map(\.bareID))
        for id in found.tests.subtracting(listed) {
            warnings.append("console reports \(id), which the xUnit file does not list")
        }
        warnUnattributed(found.outputs, owners: found.owners, failures: failures)
        for (output, owner) in zip(found.outputs, found.owners) {
            if let owner { add(output, owner: failures[owner]) }
        }
        warnings.sort()
    }

    /// The failures no output could be given to. A crash line says what became of a test without one.
    private mutating func warnUnattributed(
        _ outputs: [CorelibsProcessOutput], owners: [Int?], failures: [XUnitTestCase]
    ) {
        let counts = Dictionary(grouping: outputs.compactMap(\.test)) { $0 }.mapValues(\.count)
        let owned = Set(owners.compactMap(\.self))
        for (id, places) in Dictionary(grouping: failures.indices, by: { failures[$0].bareID }) {
            let missing = places.filter { !owned.contains($0) }.map { failures[$0].runnerID }.sorted()
            guard !missing.allSatisfy({ crashes[$0] != nil }) else { continue }
            let names = missing.joined(separator: ", ")
            warnings.append("console outputs of \(id): \(counts[id] ?? 0), failures: \(places.count); "
                + "none is attributed to \(names)")
        }
    }

    /// Adds one output with its owner's runner ID in place of the bare one.
    private mutating func add(_ output: CorelibsProcessOutput, owner: XUnitTestCase) {
        var output = output
        output.assume(owner.bareID)
        let id = owner.runnerID
        lines.append(("", .started(runnerID: id)))
        defer { lines.append(("", .suite)) }
        if let crash = crashes[id] {
            lines += output.crashLog(signal: crash.signal).map { ($0, nil) }
            return
        }
        for entry in output.hasFinished ? output.entries[...] : Self.trimmed(output.entries) {
            add(entry, owner: id)
        }
        warnMissingLines(of: output, owner: id)
        if output.isComplete || !output.hasStarted, !output.hasFinished {
            // It ended by itself, or before the test started: not a crash, whatever line is missing.
            lines.append(("", .finished(runnerID: id)))
        }
        if let counts = output.counts, counts.unexpected == counts.failures {
            lines.append(("", .executed(unexpected: counts.unexpected)))
        }
    }

    /// Without the empty lines around it, SwiftPM's own among them.
    private static func trimmed(_ entries: [CorelibsProcessOutput.Entry]) -> ArraySlice<CorelibsProcessOutput.Entry> {
        guard let last = entries.lastIndex(where: { !$0.text.isEmpty }) else { return [] }
        return entries[...last].drop(while: \.text.isEmpty)
    }

    /// SwiftPM reads a process's output in pieces and drops each piece that is not valid UTF-8 by itself,
    /// XCTest's lines in it too; XCTest's own count tells.
    private mutating func warnMissingLines(of output: CorelibsProcessOutput, owner: String) {
        let shown = output.entries.count { if case .issue = $0.line { true } else { false } }
        if let counts = output.counts, counts.failures > shown {
            warnings.append("console shows \(shown) of the \(counts.failures) failures XCTest counted in \(owner): "
                + "SwiftPM drops output that is not valid UTF-8, or splits a character")
        } else if !output.hasStarted, output.counts == nil {
            warnings.append("the process of \(owner) ended before the test's first line")
        }
    }

    private mutating func add(_ entry: CorelibsProcessOutput.Entry, owner: String) {
        switch entry.line {
        case .finished:
            lines.append((entry.text, .finished(runnerID: owner)))

        case let .issue(_, path, line, message):
            let (printed, place) = paths.split(path)
            if !printed.isEmpty { lines.append((Substring(printed), nil)) }
            lines.append((entry.text.dropFirst(printed.count), .issue(
                runnerID: owner, path: place, line: line, message: message
            )))

        default:
            lines.append((entry.text, nil))
        }
    }
}
