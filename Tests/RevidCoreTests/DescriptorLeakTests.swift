import Foundation
@testable import RevidCore
import Testing

/// E108: capturing a command's output leaves no descriptor open in revid.
@Suite("E108: captured commands leak no descriptors")
struct DescriptorLeakTests {
    /// Calls per check; a leak of one descriptor per call shows as this many. Other suites run in
    /// parallel and open files of their own, so the bound leaves room for them.
    private static let calls = 60
    private static let bound = 20

    private static func openDescriptors() -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count) ?? 0
    }

    private static func growth(_ body: () throws -> Void) rethrows -> Int {
        let before = openDescriptors()
        for _ in 0..<calls {
            try body()
        }
        return openDescriptors() - before
    }

    @Test("A drained pipe is closed, and its data read whole")
    func drainedPipe() throws {
        let growth = try Self.growth {
            let pipe = Pipe()
            try pipe.fileHandleForWriting.write(contentsOf: Data("abc".utf8))
            try pipe.fileHandleForWriting.close()
            #expect(pipe.readToEndAndClose() == Data("abc".utf8))
        }
        #expect(growth < Self.bound, "\(growth) descriptors left open")
    }

    @Test("The session's process scan, which runs every second, leaks nothing")
    func processScan() {
        let growth = Self.growth { #expect(!ProcessSession.processTable().isEmpty) }
        #expect(growth < Self.bound, "\(growth) descriptors left open")
    }

    @Test("A git invocation leaks nothing")
    func gitInvocation() throws {
        let growth = try Self.growth {
            let status = try GitProcess.run(["--version"]).exitStatus
            #expect(status == 0)
        }
        #expect(growth < Self.bound, "\(growth) descriptors left open")
    }
}
