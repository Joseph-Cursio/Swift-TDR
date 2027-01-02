import Foundation
import TDReviewCore
import Testing

/// NFR-7, E157: what the real SwiftPM leaves in `TMPDIR`. Runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr removes the lock files that SwiftPM makes for its workspaces (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct TemporaryFilesEndToEndTests {
    private static func manifest(_ name: String, _ rest: String) -> String {
        "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"\(name)\", \(rest))\n"
    }

    /// In a folder whose name has a space and an accent, with a dependency, for which SwiftPM locks one file more.
    private static func commit(_ fixture: GitFixture, dependency: GitFixture) throws -> (base: String, head: String) {
        try dependency.write("Package.swift", manifest("Adder", """
            products: [.library(name: "Adder", targets: ["Adder"])], targets: [.target(name: "Adder")]
            """))
        try dependency.write("Sources/Adder/Adder.swift", "public func add(_ a: Int, _ b: Int) -> Int { a + b }\n")
        let revision = try dependency.commit("adder")
        let package = "Übung mono/"
        try fixture.write(package + "Package.swift", manifest("Calc", """
            dependencies: [.package(url: "file://\(dependency.root.path)", revision: "\(revision)")],
            targets: [
                .target(name: "Calc", dependencies: [
                    .product(name: "Adder", package: "\(dependency.root.lastPathComponent)"),
                ]),
                .testTarget(name: "CalcTests", dependencies: ["Calc"]),
            ]
            """))
        let tests = "import Calc\nimport Testing\n\n@Test func two() { #expect(Calc.two == 2) }\n"
        try fixture.write(package + "Tests/CalcTests/CalcTests.swift", tests)
        func source(_ sum: String) -> String {
            "import Adder\npublic enum Calc { public static let two = add(\(sum)) }\n"
        }
        try fixture.write(package + "Sources/Calc/Calc.swift", source("1, 1"))
        let base = try fixture.commit("base")
        try fixture.write(package + "Sources/Calc/Calc.swift", source("2, 0"))
        return (base, try fixture.commit("head"))
    }

    @Test("With a TMPDIR of its own and a package that has a dependency, only the shared locks stay")
    func ownTemporaryDirectory() throws {
        let (fixture, dependency) = (try GitFixture(), try GitFixture())
        defer {
            fixture.remove()
            dependency.remove()
        }
        let commits = try Self.commit(fixture, dependency: dependency)
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-tmpdir-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let run = try CLIRun.tdReview(
            [
                "pr", "--package-path", fixture.root.appendingPathComponent("Übung mono").path,
                "--base", commits.base, "--head", commits.head, "--tier", "0",
            ],
            adding: ["TMPDIR": folder.path + "/"]
        )
        #expect(run.status == ExitStatus.completed.rawValue, "\(run.stderr)")
        #expect(run.stdout.contains("0 of 1 tests change outcome"), "\(run.stdout)")
        let locks = FileNames.all(in: folder.path).filter { $0.hasSuffix(".lock") }
        // That of `~/.swiftpm` shows that SwiftPM did put its locks there.
        #expect(locks.contains { $0.hasSuffix("_.swiftpm.lock") }, "\(locks)")
        #expect(!locks.contains { $0.contains("td-review-arms_") }, "\(locks)")
    }
}
