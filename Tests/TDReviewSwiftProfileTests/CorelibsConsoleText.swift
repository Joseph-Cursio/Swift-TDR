import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile

/// Builds Linux `swift test --parallel` consoles for tests (E112), in module `T` run by `T-test-runner`.
enum CorelibsConsoleText {
    private static let time = "2026-12-15 22:46:12.100"

    /// A process's first lines, up to its test's.
    static func opening(_ suite: String) -> String {
        "Test Suite 'Selected tests' started at \(time)\nTest Suite '\(suite)' started at \(time)\n"
    }

    /// The same with the test's own (`Class.method`).
    static func start(_ name: String) -> String {
        opening(String(name.prefix { $0 != "." })) + "Test Case '\(name)' started at \(time)\n"
    }

    static func summary(_ suite: String, unexpected: Int = 0) -> String {
        let counts = "\t Executed 1 test, with 1 failure (\(unexpected) unexpected) in 0.002 (0.002) seconds\n"
        return "Test Suite '\(suite)' failed at \(time)\n\(counts)"
            + "Test Suite 'Selected tests' failed at \(time)\n\(counts)\n"
    }

    static func failed(_ name: String) -> String {
        "/w/Tests/T/K.swift:3: error: \(name) : failed - real\nTest Case '\(name)' failed (0.002 seconds)\n"
            + summary(String(name.prefix { $0 != "." }))
    }

    static func trap(_ message: String, _ line: Int) -> String {
        "T/K.swift:\(line): Fatal error: \(message) \(line)!\n"
    }

    static func signal(_ number: Int) -> String {
        "*** Signal \(number): Backtracing from 0xffff9320d824... done ***\n\n"
    }

    /// `program` is its first image's; `heading` the one of a trap that was not inlined.
    static func dump(
        _ frame: String,
        thread: String = "T-test-runner",
        program: String = "",
        heading: String = "Program crashed: System trap at 0x0000ffff9320d824"
    ) -> String {
        let image = program.isEmpty ? ""
            : "0x0000aaaaba1f0000–0x0000aaaaba1fb1a8 7461f9d6f56f3f2a183101f0136c9a4b \(program)  /b/\(program)\n"
        return """
        *** \(heading) ***

        Thread 0 "\(thread)" crashed:

        0 [ra] 0x0000ffff936632cc \(frame)() + 143 in T.so at /w/Tests/T/K.swift:1:19

        Images (20 omitted):

        \(image)
        Backtrace took 0.07s


        """
    }

    /// What the runtime prints with its backtracer off.
    static func stack(_ frame: String) -> String {
        """
        Current stack trace:
        0    libswiftCore.so                    0x0000ffff8ae4cac8 swift_reportError + 44
        1    T-test-runner                      0x0000aaaac40e2cc8 \(frame)() + 11464

        """
    }

    static func crashLine(_ id: String, signal: Int = 5, runner: String = "T-test-runner") -> String {
        "error: Process '/b/\(runner) \(id)' exited with unexpected signal code \(signal)\n"
    }

    static func read(_ console: String, failing: [String]) throws -> RunReading {
        let xml = failing.map { id in
            let parts = id.split(separator: "/")
            return #"<testcase classname="\#(parts[0])" name="\#(parts[1])">"#
                + #"<failure message="failure"></failure></testcase>"#
        }
        return try XCTestResultReader(packageRoot: "/w", locator: nil, dialect: .corelibs).read(
            xunit: Data("<testsuites><testsuite>\(xml.joined())</testsuite></testsuites>".utf8), console: console
        )
    }

    /// Each crashed test's log.
    static func logs(_ console: String, failing: String...) throws -> [String: String] {
        let tests = try read(console, failing: failing).tests
        return Dictionary(uniqueKeysWithValues: tests.compactMap { test in
            test.cell?.log.map { (test.runnerID, $0) }
        })
    }
}
