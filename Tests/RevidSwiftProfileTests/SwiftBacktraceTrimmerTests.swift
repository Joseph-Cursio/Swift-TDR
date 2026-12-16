import Foundation
@testable import RevidSwiftProfile
import Testing

/// NO-2, E112: a crash log keeps the crashed thread of a Swift backtrace.
@Suite("Swift backtraces in crash logs (NO-2)")
struct SwiftBacktraceTrimmerTests {
    private static func lines(_ text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    private static func trace(frames: [String]) -> [String] {
        let start = """
            *** Signal 5: Backtracing from 0xffff9c3ad824... done ***

            *** Program crashed: System trap at 0x0000ffff9c3ad824 ***

            Thread 5 "W" crashed:

            """
        let rest = """

            Thread 0 "main":

            0 0x0000ffff8d851d00 wait in libc.so.6

            Registers:
             x0 0x0000000000000006  6

            Images (2 omitted):

            0x0000aaaad3f80000 libc.so.6

            Backtrace took 0.03s

            """
        return lines(start) + frames + lines(rest)
    }

    @Test("Only the crashed thread stays, without addresses; what surrounds the backtrace is untouched")
    func crashedThreadOnly() {
        let before = ["printed 0xdeadbeef", "Lib/L.swift:1: Fatal error: no"]
        let lines = before + ["swift-runtime: failed to suspend thread 901 retrying..."]
            + Self.trace(frames: ["0 [ra] 0x0000ffff8f66789c f() + 1 in T at /w/L.swift:1:2"]) + ["after"]
        #expect(SwiftBacktraceTrimmer.trim(lines) == before + [
            "*** Signal 5: Backtracing from 0x…... done ***", "",
            "*** Program crashed: System trap at 0x… ***", "", "Thread … \"W\" crashed:", "",
            "0 [ra] 0x… f() + 1 in T at /w/L.swift:1:2", "",
            SwiftBacktraceTrimmer.omittedRest, "", "after",
        ])
    }

    @Test("A long stack keeps its first frames")
    func longStack() {
        let frames = (0..<100).map { "\($0) [ra] 0x0000ffff8f66789c recurse(_:) + 1 in T at /w/Sources/L.swift:1:2" }
        let kept = SwiftBacktraceTrimmer.trim(Self.trace(frames: frames))
        #expect(kept.contains { $0.hasPrefix("0 [ra]") })
        #expect(!kept.contains { $0.hasPrefix("99 [ra]") })
        #expect(kept.filter { $0 == SwiftBacktraceTrimmer.omittedFrames }.count == 1)
        #expect(kept.joined(separator: "\n").utf8.count < SwiftBacktraceTrimmer.frameLimit + 300)
    }

    @Test("SwiftPM's crash line inside the register dump is kept, and text without a backtrace is unchanged")
    func crashLineInside() throws {
        let crash = "error: Process '/b/T-test-runner' exited with unexpected signal code 5"
        var lines = Self.trace(frames: [])
        let registers = try #require(lines.firstIndex(of: "Registers:"))
        lines.insert(" sp 0x0000ffff9603e570  01 00" + crash, at: registers + 1)
        #expect(SwiftBacktraceTrimmer.trim(lines).contains(crash))
        let plain = "Thread 1:\nRegisters:\nImages:\n0xffff9c3ad824\n"
        #expect(SwiftBacktraceTrimmer.trim(plain) == plain)
    }

    @Test("Two backtraces in one log each keep their first frames")
    func twoBacktraces() {
        let traces = ["child", "parent"].flatMap { name in
            Self.trace(frames: (0..<40).map {
                "\($0) [ra] 0x0000ffff8f66789c \(name)\($0)() + 1 in T at /w/Sources/L.swift:1:2"
            })
        }
        let kept = SwiftBacktraceTrimmer.trim(traces)
        #expect(kept.contains { $0.contains(" child0() ") })
        #expect(kept.contains { $0.contains(" parent0() ") })
        #expect(kept.filter { $0 == SwiftBacktraceTrimmer.omittedRest }.count == 2)
    }

    @Test("A backtrace without registers or images ends at its last line")
    func noRegisters() {
        var lines = Self.trace(frames: ["0 [ra] 0x0000ffff8f66789c f() + 1 in T"])
        lines.removeAll { $0.hasPrefix("Registers") || $0.hasPrefix("Images") || $0.hasPrefix("Thread 0") }
        let kept = SwiftBacktraceTrimmer.trim(lines + ["after"])
        #expect(kept.contains("0 [ra] 0x… f() + 1 in T"))
        #expect(kept.last == "after")
    }

    @Test("Lines a test printed that look like a backtrace's are kept, as is a trap inside a dump")
    func printedLookalikes() throws {
        let printed = [
            "*** Program crashed: not really", "*** Signal 0xdeadbeef handled", "Images loaded: 3", "state: ready",
            "*** Program crashed: again ***", "Registers: none", "Lib/L.swift:11: Fatal error: the real one",
        ]
        #expect(SwiftBacktraceTrimmer.trim(printed) == printed)
        #expect(SwiftBacktraceTrimmer.trim(printed + Self.trace(frames: [])).starts(with: [printed[0]]))
        var lines = Self.trace(frames: [])
        lines.insert("L.swift:1: Fatal error: other", at: try #require(lines.firstIndex(of: "Registers:")) + 1)
        #expect(SwiftBacktraceTrimmer.trim(lines).contains("L.swift:1: Fatal error: other"))
    }

    @Test("What differs between runs is blanked; a near-null address is not (NFR-1)")
    func blanking() {
        let report = [
            "Simultaneous accesses to 0xaaab00073090, but modification requires exclusive access.",
            "0    libswiftCore.so                    0x0000ffff9c91c870 <unavailable>", "printed 0xaaab00073090",
        ]
        let null = "Bad pointer dereference at 0x0000000000000008"
        let trace = Self.trace(frames: []).map {
            $0.replacingOccurrences(of: "System trap at 0x0000ffff9c3ad824", with: null)
        }
        let kept = SwiftBacktraceTrimmer.trim(report + trace)
        #expect(kept.starts(with: [
            "Simultaneous accesses to 0x…, but modification requires exclusive access.",
            "0    libswiftCore.so                    0x… <unavailable>", "printed 0xaaab00073090",
        ]))
        #expect(kept.contains("*** Program crashed: Bad pointer dereference at 0x0000000000000008 ***"))
    }
}
