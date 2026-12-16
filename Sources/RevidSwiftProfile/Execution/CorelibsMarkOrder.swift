/// E112: where each test's `started` and last lines stand in a console.
struct CorelibsMarkOrder {
    private var started: [String: [Int]] = [:]
    private var finished: [String: [Int]] = [:]
    private let failures: [String: Int]
    /// The `started` lines that failing tests need, in order: there are no more of them than failures, so none
    /// is one that another test printed.
    private let needed: [Int]

    /// `failures` is the number of failures of each test.
    init(_ marks: [CorelibsConsoleLine.Mark?], failures: [String: Int]) {
        self.failures = failures
        for (index, mark) in marks.enumerated() {
            guard let mark else { continue }
            switch mark.kind {
            case .started:
                started[mark.id, default: []].append(index)

            case .finished:
                finished[mark.id, default: []].append(index)
            }
        }
        needed = started.filter { $0.value.count <= failures[$0.key, default: 0] }.flatMap(\.value).sorted()
    }

    /// The test running at line `index` prints its last line later: it still runs, so a process
    /// start there is one it printed. A second `started` line first means a namesake's. So does another test's
    /// only output where a `started` line of this name is missing: SwiftPM can drop the namesake's.
    func finishes(_ id: String, after index: Int) -> Bool {
        guard let end = finished[id]?.first(where: { $0 > index }) else { return false }
        return (started[id]?.first { $0 > index }.map { end < $0 } ?? true)
            && (started[id, default: []].count >= failures[id, default: 0]
                || firstNeeded(after: index).map { end < $0 } ?? true)
    }

    private func firstNeeded(after index: Int) -> Int? {
        var range = needed.indices
        while !range.isEmpty {
            let middle = range.lowerBound + range.count / 2
            range = needed[middle] > index ? range.lowerBound..<middle : (middle + 1)..<range.upperBound
        }
        return range.lowerBound < needed.count ? needed[range.lowerBound] : nil
    }
}
