/// One test process's share of a run (SW-19): SwiftPM runs each test bundle, and under
/// `--parallel` each XCTest test, in a process of its own.
public struct ProcessSegment: Hashable, Sendable, Codable {
    /// Position in the channel's output, from 0.
    public var index: Int
    /// The test modules the process reported tests for, sorted.
    public var modules: [String]
    /// The process reported the end of its run. `false` means it died first, so tests
    /// without an outcome are left for isolated reruns (EX-9).
    public var completed: Bool
    /// Tests the process listed, ran or skipped.
    public var testCount: Int

    public init(index: Int, modules: [String], completed: Bool, testCount: Int) {
        self.index = index
        self.modules = modules.sorted()
        self.completed = completed
        self.testCount = testCount
    }
}
