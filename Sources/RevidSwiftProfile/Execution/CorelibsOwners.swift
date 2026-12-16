/// SW-26, E112: which of xUnit's failures each output belongs to.
///
/// SwiftPM prints the outputs of failing tests and writes xUnit's test cases from one array, in one order
/// (`ParallelTestRunner.run`). So the outputs, some of which may be missing, are in the order of the failures,
/// and one that names its test belongs to a failure of that name. An output is attributed when only one
/// failure can be its own.
enum CorelibsOwners {
    /// What an output says of its test.
    enum Name: Hashable {
        /// `Class/method`, from the test's own lines.
        case test(String)
        /// `Class`, from its suite's first line, when the process ended before the test started.
        case suite(String)
        case unknown

        func matches(_ id: String) -> Bool {
            switch self {
            case .test(let test): test == id
            case .suite(let suite): id.hasPrefix(suite + "/")
            case .unknown: true
            }
        }
    }

    /// For each output the index of its failure, by bare ID; `nil` where more than one is possible.
    static func indices(of outputs: [Name], in failures: [String]) -> [Int?] {
        guard let ranges = ranges(of: outputs, in: failures) else { return byName(outputs, failures) }
        return ranges.map { $0.count == 1 ? $0.lowerBound : nil }
    }

    /// For each output the first and the last failure it can have; `nil` when the order does not hold.
    static func ranges(of outputs: [Name], in failures: [String]) -> [ClosedRange<Int>]? {
        guard let first = earliest(outputs, failures),
              let last = earliest(outputs.reversed(), failures.reversed()) else {
            return nil
        }
        return zip(first, last.reversed()).map { $0...(failures.count - 1 - $1) }
    }

    /// The first failure each output can have with the ones before it placed; `nil` when they cannot all be placed.
    private static func earliest(_ outputs: [Name], _ failures: [String]) -> [Int]? {
        var indices: [Int] = []
        var next = 0
        for output in outputs {
            while next < failures.count, !output.matches(failures[next]) { next += 1 }
            guard next < failures.count else { return nil }
            indices.append(next)
            next += 1
        }
        return indices
    }

    /// When the overall order does not hold: in order within each name whose counts agree.
    private static func byName(_ outputs: [Name], _ failures: [String]) -> [Int?] {
        let places = Dictionary(grouping: failures.indices) { failures[$0] }
        let counts = Dictionary(grouping: outputs) { $0 }.mapValues(\.count)
        var used: [String: Int] = [:]
        return outputs.map { output in
            guard case .test(let test) = output, let own = places[test], own.count == counts[output] else { return nil }
            defer { used[test, default: 0] += 1 }
            return own[used[test, default: 0]]
        }
    }
}
