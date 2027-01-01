import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// The pieces of the Swift arm runner that need no build: filters, the toolchain line,
/// determinism controls and fingerprint comparison (EX-9, EX-10, EX-11).
@Suite("Swift arms: test filters, toolchain, controls, comparability")
struct SwiftArmPartsTests {
    @Test("A Swift Testing filter is anchored at the module and ends at the name; XCTest's at both ends")
    func filters() throws {
        let key = TestKey(module: "LibTests", suitePath: ["Outer", "Inner"], name: "rounds(value:)")
        #expect(SwiftTestFilter.swiftTesting(key) == #"^LibTests\.Outer/Inner/rounds\(value:\)"#)
        let free = TestKey(module: "M", suitePath: [], name: "free()")
        #expect(SwiftTestFilter.swiftTesting(free) == #"^M\.free\(\)"#)
        let xctest = TestKey(module: "M", suitePath: ["C"], name: "testX")
        #expect(SwiftTestFilter.xctest(xctest) == #"^M\.C/testX$"#)
        let regex = try NSRegularExpression(pattern: SwiftTestFilter.swiftTesting(key))
        let id = "LibTests.Outer/Inner/rounds(value:)/F.swift:3:6"
        #expect(regex.firstMatch(in: id, range: NSRange(id.startIndex..., in: id)) != nil)
        let other = "LibTests.Outer/Inner/rounds(value:other:)/F.swift:3:6"
        #expect(regex.firstMatch(in: other, range: NSRange(other.startIndex..., in: other)) == nil)
    }

    @Test("The toolchain's major and minor version come from swift --version")
    func toolchain() {
        let line = "swift-driver version: 1.168.6 Apple Swift version 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1)"
        #expect(SwiftToolchain.majorMinor(line) == "6.4")
        #expect(SwiftToolchain.majorMinor("Swift version 6.3.1-dev (LLVM …)") == "6.3")
        #expect(SwiftToolchain.majorMinor("no version here") == nil)
    }

    @Test("A test process gets the pinned controls, its own home and temporary directory, and no other variable")
    func testEnvironment() {
        let environment = SwiftDeterminismControls.testEnvironment(home: "/h", temporary: "/t")
        #expect(environment["SWIFT_DETERMINISTIC_HASHING"] == "1")
        #expect(environment["TZ"] == "UTC")
        #expect(environment["LC_ALL"] == "C")
        #expect(environment["HOME"] == "/h")
        #expect(environment["CFFIXED_USER_HOME"] == "/h")
        #expect(environment["TMPDIR"] == "/t/")
        let allowed = Set(SwiftDeterminismControls.passedThrough)
            .union(SwiftDeterminismControls.pinned.keys).union(["HOME", "CFFIXED_USER_HOME", "TMPDIR"])
        #expect(Set(environment.keys).isSubset(of: allowed))
    }

    @Test("E105: the pinned LC_ALL is a locale the C library accepts in the test environment")
    func localePinTakes() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-lc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let log = directory.appendingPathComponent("log").path
        // Perl's setlocale(LC_ALL, "") reads LC_ALL as any C program does: undef when the name is not a locale
        // (en_US_POSIX before E105 printed "rejected").
        let request = ProcessRequest(
            executable: "/usr/bin/perl",
            arguments: ["-MPOSIX", "-e", #"print setlocale(LC_ALL, "") // "rejected""#],
            environment: SwiftDeterminismControls.testEnvironment(home: directory.path, temporary: directory.path),
            directory: directory.path,
            logPath: log,
            inactivityTimeout: 30
        )
        let outcome = try SupervisedProcess.run(request)
        #expect(outcome.termination == .exited(0))
        #expect(try String(contentsOfFile: log, encoding: .utf8) == SwiftDeterminismControls.pinned["LC_ALL"])
    }

    @Test("EX-10: an arm whose fingerprint differs from the first arm that ran is INFRA")
    func comparability() {
        let reference = EnvironmentFingerprint(["toolchain": "6.4", "os": "27.3", "channels": "a"])
        let other = EnvironmentFingerprint(["toolchain": "6.3", "os": "27.3", "channels": "b"])
        let arms = SwiftMatrixPipeline.comparability([
            ArmResult(arm: .r00, status: .ran, fingerprint: reference),
            ArmResult(arm: .r11, status: .ran, fingerprint: other),
        ])
        #expect(arms[0].status == .ran)
        #expect(arms[1].status == .infra)
        #expect(arms[1].statusDetail == "fingerprint differs from R00: toolchain")
        let channelsOnly = SwiftMatrixPipeline.comparability([
            ArmResult(arm: .r00, status: .ran, fingerprint: reference),
            ArmResult(arm: .r11, status: .ran, fingerprint: EnvironmentFingerprint(["toolchain": "6.4", "os": "27.3"])),
        ])
        #expect(channelsOnly[1].status == .ran)
    }
}
