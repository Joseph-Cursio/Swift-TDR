import Foundation
@testable import TDReviewCore
import Testing

/// E108: capturing a command's output leaves no descriptor open in TD-Review.
///
/// Each check runs in a process of its own (an exit test). The suites that run in parallel in this one hold dozens
/// of descriptors for a moment, which can look like a leak or hide one (#37).
@Suite("E108: captured commands leak no descriptors")
struct DescriptorLeakTests {
    /// Calls per check; a leak of one descriptor per call shows as this many.
    private static let calls = 60
    /// Room for a descriptor or two that the system opens for itself.
    private static let bound = 5

    private static func openDescriptors() throws -> Int {
        try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count
    }

    /// The descriptors that `calls` calls of `body` leave open, after one that opens what stays open for good.
    private static func growth(_ body: () throws -> Void) throws -> Int {
        try body()
        let before = try openDescriptors()
        for _ in 0..<calls {
            try body()
        }
        return try openDescriptors() - before
    }

    @Test("A drained pipe is closed, and its data read whole")
    func drainedPipe() async {
        await #expect(processExitsWith: .success) {
            // Kept, since a pipe that goes away closes its descriptors itself.
            var pipes: [Pipe] = []
            let growth = try Self.growth {
                let pipe = Pipe()
                pipes.append(pipe)
                try pipe.fileHandleForWriting.write(contentsOf: Data("abc".utf8))
                try pipe.fileHandleForWriting.close()
                #expect(pipe.readToEndAndClose() == Data("abc".utf8))
            }
            #expect(growth < Self.bound, "\(growth) descriptors left open")
        }
    }

    @Test("The session's process scan, which runs every second, leaks nothing")
    func processScan() async {
        await #expect(processExitsWith: .success) {
            let growth = try Self.growth { #expect(!ProcessSession.processTable().isEmpty) }
            #expect(growth < Self.bound, "\(growth) descriptors left open")
        }
    }

    @Test("A git invocation leaks nothing")
    func gitInvocation() async {
        await #expect(processExitsWith: .success) {
            let growth = try Self.growth {
                let status = try GitProcess.run(["--version"]).exitStatus
                #expect(status == 0)
            }
            #expect(growth < Self.bound, "\(growth) descriptors left open")
        }
    }
}
