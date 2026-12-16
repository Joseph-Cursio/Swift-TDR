/// SW-26, E112: a Linux console split into what each test process printed.
struct CorelibsProcesses {
    /// SwiftPM's word on how the processes ended.
    struct Ends {
        /// The runners it reported a crash of.
        var programs: Set<String> = []
        /// The signal of the failures of one name; where they differ, of one that crashed.
        var signals: [CorelibsOwners.Name: Int] = [:]
        /// By place in ``CorelibsProcesses/outputs``, where the output's place says more than its name.
        var placed: [Int: Int?] = [:]

        func signal(of name: CorelibsOwners.Name, at place: Int) -> Int? { placed[place] ?? signals[name] }
    }

    private(set) var outputs: [CorelibsProcessOutput] = []
    private let ends: Ends

    /// `failures` is the number of failures of each test, by bare ID.
    init(_ console: [Substring], failures: [String: Int], ends: Ends) {
        self.ends = ends
        let lines = console[..<Self.closingNote(console)]
        let blocks = Self.blocks(lines, failures: failures)
        var tail = blocks[0].lines.suffix(from: Self.preambleEnd(blocks[0].lines))
        // Each block's text after the end of its process is the next one's.
        for block in blocks.dropFirst() {
            tail = takeHeadless(from: tail)
            let early = tail + block.early
            tail = add(CorelibsProcessOutput(
                lines: early + block.lines, earlyCount: early.count, programs: ends.programs
            ))
        }
        // Nothing starts after the last output, so what is left is its own.
        tail = takeHeadless(from: tail)
        outputs.indices.last.map { outputs[$0].append(tail) }
    }

    /// The console from each process's first line to the next one's. The first block is what SwiftPM printed
    /// before any output.
    private static func blocks(
        _ lines: ArraySlice<Substring>, failures: [String: Int]
    ) -> [(early: [Substring], lines: [Substring])] {
        let marks = lines.map { $0.contains("Test Case '") ? CorelibsConsoleLine.mark(in: $0) : nil }
        let order = CorelibsMarkOrder(marks, failures: failures)
        var blocks: [(early: [Substring], lines: [Substring])] = [([], [])]
        var running: String?
        var ended = true
        for (index, text) in lines.enumerated() {
            if let start = text.contains("Test Suite '") ? CorelibsConsoleLine.processStart(in: text) : nil,
               ended || running.map({ !order.finishes($0, after: index) }) ?? true {
                blocks.append((start > text.startIndex ? [text[..<start]] : [], [text[start...]]))
                running = nil
                ended = false
                continue
            }
            blocks[blocks.count - 1].lines.append(text)
            guard let mark = marks[index], !ended else { continue }
            if running == nil, mark.kind == .started {
                running = mark.id
            } else if mark.kind == .finished, mark.id == running {
                ended = true
            }
        }
        return blocks
    }

    /// Adds an output and gives the lines after its end.
    private mutating func add(_ output: CorelibsProcessOutput) -> ArraySlice<Substring> {
        var output = output
        let tail = output.cut(signal: ends.signal(of: output.name, at: outputs.count))
        outputs.append(output)
        return tail
    }

    /// Takes the outputs out of `text` whose first lines SwiftPM dropped: each still has its closing summary.
    private mutating func takeHeadless(from text: ArraySlice<Substring>) -> ArraySlice<Substring> {
        let summaries = text.indices.filter { CorelibsConsoleLine.isProcessEnd(text[$0]) }
        var rest = text
        for number in summaries.indices {
            let limit = number + 1 < summaries.count ? summaries[number + 1] : text.endIndex
            let tail = add(CorelibsProcessOutput(
                lines: Array(rest[..<limit]), earlyCount: 0, programs: ends.programs
            ))
            rest = text[(limit - tail.count)...]
        }
        return rest
    }

    /// Where SwiftPM's note of the targets that failed starts, after the last output.
    private static func closingNote(_ lines: [Substring]) -> Int {
        guard let note = lines.lastIndex(of: "Note: Some test targets reported failures:"),
              lines[(note + 1)...].allSatisfy({ $0.isEmpty || $0.hasPrefix("  - ") }) else {
            return lines.count
        }
        return note
    }

    /// After SwiftPM's last progress line.
    private static func preambleEnd(_ lines: [Substring]) -> Int {
        let last = lines.lastIndex { $0.hasPrefix("[") && $0.contains("] Testing ") }
        return last.map { $0 + 1 } ?? lines.count
    }
}
