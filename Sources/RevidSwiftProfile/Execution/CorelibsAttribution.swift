/// SW-26, E112: the outputs of failing tests in a Linux console, each with the failure it belongs to.
///
/// Where an output ends depends on how its process did, which SwiftPM's crash line says by the full runner ID,
/// while the output names its test only. Where failures of one name ended differently, the outputs are read
/// twice: first to find whose they are, then with the owner's signal.
struct CorelibsAttribution {
    let outputs: [CorelibsProcessOutput]
    /// For each output the index of its failure; `nil` where more than one is possible.
    let owners: [Int?]
    /// The tests the console has an output of, by bare ID.
    let tests: Set<String>

    init(_ console: CorelibsCrashLines, failures: [XUnitTestCase]) {
        let ids = failures.map(\.bareID)
        let counts = Dictionary(grouping: ids) { $0 }.mapValues(\.count)
        let crashed = Dictionary(console.crashes.map { ($0.id, $0.signal) }) { _, last in last }
        let groups = Self.groups(failures.map { ($0.bareID, crashed[$0.runnerID]) })
        var ends = CorelibsProcesses.Ends(programs: Set(console.crashes.map(\.program)))
        ends.signals = groups.compactMapValues { $0.lazy.compactMap(\.signal).first }
        var processes = CorelibsProcesses(console.rest, failures: counts, ends: ends).outputs
        let mixed = groups.filter { Set($0.value.map(\.signal)).count > 1 }
        let names = processes.map(\.name)
        if names.contains(where: { mixed[$0] != nil }) {
            let places = processes.indices.filter { processes[$0].test.map { counts[$0] != nil } ?? true }
            let ranges = CorelibsOwners.ranges(of: places.map { names[$0] }, in: ids)
            for (place, range) in zip(places, ranges ?? []) {
                guard let group = mixed[names[place]] else { continue }
                let signals = group.filter { range.contains($0.index) }.map(\.signal)
                // Where its own is not known, a crash's: an output that ends too late is better than one
                // without its crash.
                ends.placed[place] = .some(signals.compactMap(\.self).first)
            }
            let again = CorelibsProcesses(console.rest, failures: counts, ends: ends).outputs
            // Not when it found other outputs, whose places are not the ones the signals were found for.
            if again.map(\.name) == names { processes = again }
        }
        tests = Set(processes.compactMap(\.test))
        outputs = processes.filter { $0.test.map { counts[$0] != nil } ?? true }
        owners = CorelibsOwners.indices(of: outputs.map(\.name), in: ids)
    }

    /// The failures of each test and of each class, with their signals.
    private static func groups(
        _ failures: [(id: String, signal: Int?)]
    ) -> [CorelibsOwners.Name: [(index: Int, signal: Int?)]] {
        var groups: [CorelibsOwners.Name: [(index: Int, signal: Int?)]] = [:]
        for (index, failure) in failures.enumerated() {
            let suite = String(failure.id.prefix { $0 != "/" })
            for name in [CorelibsOwners.Name.test(failure.id), .suite(suite)] {
                groups[name, default: []].append((index, failure.signal))
            }
        }
        return groups
    }
}
