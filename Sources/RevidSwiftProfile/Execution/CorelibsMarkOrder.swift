/// E112: where each test's `started` and last lines stand in a console.
struct CorelibsMarkOrder {
    private var started: [String: [Int]] = [:]
    private var finished: [String: [Int]] = [:]

    init(_ marks: [CorelibsConsoleLine.Mark?]) {
        for (index, mark) in marks.enumerated() {
            guard let mark else { continue }
            switch mark.kind {
            case .started:
                started[mark.id, default: []].append(index)

            case .finished:
                finished[mark.id, default: []].append(index)
            }
        }
    }

    /// The test running at line `index` prints its last line later: it still runs, so a process
    /// start there is one it printed. A second `started` line first means a namesake's.
    func finishes(_ id: String, after index: Int) -> Bool {
        guard let end = finished[id]?.first(where: { $0 > index }) else { return false }
        return started[id]?.first { $0 > index }.map { end < $0 } ?? true
    }
}
