import Foundation
import Synchronization
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E156: the steps that a runner announces. Its processes fail at once, since their package directory does not exist.
/// So every test is left without a result and is run again.
@Suite("E156: a runner says when it runs tests and when it runs them again")
struct RunnerStepTests {
    private final class Steps: Sendable {
        private let value = Mutex<[RunStep]>([])

        var all: [RunStep] { value.withLock(\.self) }

        func add(_ step: RunStep) {
            value.withLock { $0.append(step) }
        }
    }

    private static let swiftTesting = ["Tests/LibTests/T.swift": "import Testing\n@Test func t() {}\n"]
    private static let both = swiftTesting.merging([
        "Tests/LibTests/X.swift": "import XCTest\nfinal class X: XCTestCase { func testX() {} }\n",
    ]) { first, _ in first }

    private static func steps(_ tests: [String: String], as step: RunStep? = nil) throws -> [RunStep] {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-e156-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let context = PipelineTimingTests.context(root: root.path, clock: .monotonic, testFiles: tests)
        let steps = Steps()
        var runner = SwiftMatrixPipeline.runner(for: .r11, packageRoot: root.path + "/missing", context: context)
        runner.onStep = steps.add
        _ = runner.run(selection: nil, preassigned: [], step: step)
        return steps.all
    }

    @Test("The reruns are a step of their own")
    func reruns() throws {
        #expect(try Self.steps(Self.swiftTesting) == [.testing(.r11), .rerunning(.r11)])
    }

    @Test("XCTest's first run after Swift Testing's reruns is no rerun")
    func secondFramework() throws {
        #expect(
            try Self.steps(Self.both) == [.testing(.r11), .rerunning(.r11), .testing(.r11), .rerunning(.r11)]
        )
    }

    @Test("A run to compare with a hybrid is called that, also after its reruns")
    func comparison() throws {
        let compare = RunStep.comparingWith(.r11)
        #expect(try Self.steps(Self.both, as: compare) == [compare, .rerunning(.r11), compare, .rerunning(.r11)])
    }

    @Test("Without tests nothing is announced")
    func noTests() throws {
        #expect(try Self.steps([:]).isEmpty)
    }
}
