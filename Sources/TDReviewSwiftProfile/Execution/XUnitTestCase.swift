/// One `<testcase>` of an xUnit file.
struct XUnitTestCase: Hashable, Sendable {
    var classname: String
    var name: String
    var failureMessages: [String] = []
    var skipped = false

    /// `Module.Class/method`, as xUnit spells it.
    var runnerID: String { "\(classname)/\(name)" }

    /// The runner ID without the `(unknown context at $1053ad56c)` component a private class
    /// gets, whose address changes from run to run (NFR-1).
    var keyedRunnerID: String {
        let parts = classname.split(separator: ".").filter { !$0.hasPrefix("(unknown context at ") }
        return parts.joined(separator: ".") + "/" + name
    }

    /// `Class/method`: the runner ID without its module, as Linux's XCTest names the test (E112).
    var bareID: String {
        classname.split(separator: ".").dropFirst().joined(separator: ".") + "/" + name
    }

    /// A private or nested class: `xctest -XCTest Module.Class/method` selects neither, so
    /// under `--parallel` its tests run nothing and xUnit records a pass (E9).
    var isUnselectable: Bool {
        classname.contains("(unknown context at ") || classname.split(separator: ".").count > 2
    }
}
