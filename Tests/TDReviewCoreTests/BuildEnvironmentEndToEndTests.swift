import Foundation
import TDReviewCore
import Testing

/// NFR-9, NFR-13 (E116) through the real binary: a `swift` first on `PATH` records the environment of
/// every command TD-Review starts, then runs the real one. Runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr keeps the shell's secrets from builds (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct BuildEnvironmentEndToEndTests {
    /// The manifest defines LEAKED when it can read the variable, and the test then fails.
    static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let leaked = Context.environment["TD_REVIEW_PLANTED_SECRET"] != nil
        let package = Package(
            name: "Calc",
            targets: [
                .target(name: "Calc"),
                .testTarget(
                    name: "CalcTests", dependencies: ["Calc"], swiftSettings: leaked ? [.define("LEAKED")] : []
                ),
            ]
        )
        """

    static let tests = """
        import Calc
        import Testing

        @Test func unseen() {
            #if LEAKED
            Issue.record("the manifest read the secret")
            #endif
            #expect(Calc.one == 1)
        }
        """

    @Test(
        "No swift command gets an unlisted variable, unless --pass-env names it; the warning comes first",
        arguments: [false, true]
    )
    func secret(requested: Bool) throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Self.manifest)
        try fixture.write("Sources/Calc/Calc.swift", "public enum Calc { public static let one = 1 }\n")
        try fixture.write("Tests/CalcTests/CalcTests.swift", Self.tests)
        let base = try fixture.commit("base")
        try fixture.write("Sources/Calc/Calc.swift", "public enum Calc { public static let one = 2 - 1 }\n")
        let head = try fixture.commit("head")

        let tools = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-env-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tools) }
        let log = tools.appendingPathComponent("log")
        let warnings = tools.appendingPathComponent("stderr")
        let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        try """
            #!/bin/sh
            warned=$(grep -c '^warning: td-review pr builds and runs' '\(warnings.path)')
            echo "$1 $2 warned=$warned ${TD_REVIEW_PLANTED_SECRET:-unset}" >> '\(log.path)'
            PATH='\(path)'
            exec swift "$@"

            """.write(to: tools.appendingPathComponent("swift"), atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: tools.appendingPathComponent("swift").path
        )

        let run = try CLIRun.tdReview(
            [
                "pr", "--provenance", "--package-path", fixture.root.path,
                "--base", base, "--head", head, "--tier", "0", "--all",
            ]
                + (requested ? ["--pass-env", "TD_REVIEW_PLANTED_SECRET"] : []),
            adding: ["PATH": "\(tools.path):\(path)", "TD_REVIEW_PLANTED_SECRET": "planted-secret"],
            stderrURL: warnings
        )
        #expect(run.status == ExitStatus.completed.rawValue)
        // NFR-9: the warning is on standard error, so the report's own bytes do not change.
        #expect(run.stderr.hasPrefix("warning: td-review pr builds and runs the code of both commits"))
        #expect(!run.stdout.contains("warning: td-review pr builds"))
        #expect(!run.stdout.contains("planted-secret"))
        #expect(run.stdout.contains("--pass-env passed TD_REVIEW_PLANTED_SECRET to builds and tests") == requested)

        let commands = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        // `swift --version` runs no code of either commit and keeps TD-Review's environment.
        let codeRunning = commands.filter { !$0.hasPrefix("--version") }
        for step in ["package resolve", "build ", "test "] {
            #expect(codeRunning.contains { $0.hasPrefix(step) }, "\(step): \(commands)")
        }
        #expect(codeRunning.allSatisfy { $0.contains("warned=1") }, "\(commands)")
        let seen = codeRunning.filter { $0.hasSuffix(" planted-secret") }
        #expect(seen.count == (requested ? codeRunning.count : 0), "\(commands)")
        let failed = run.stdout.contains("FAIL@A")
        #expect(failed == requested, "\(run.stdout)")
    }

    @Test("A value --pass-env passes is blanked where a failed build prints it, and a withheld one is explained")
    func failedBuild() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        // SwiftPM prints the address it cannot clone: here a closed port of this machine.
        try fixture.write("Package.swift", """
            // swift-tools-version: 6.0
            import PackageDescription
            guard let token = Context.environment["TD_REVIEW_PLANTED_SECRET"] else {
                fatalError("Please set the token")
            }
            let package = Package(
                name: "Calc",
                dependencies: [.package(url: "https://\\(token)@localhost:1/acme/foo.git", from: "1.0.0")],
                targets: [
                    .target(name: "Calc", dependencies: [.product(name: "Foo", package: "foo")]),
                    .testTarget(name: "CalcTests", dependencies: ["Calc"]),
                ]
            )
            """)
        try fixture.write("Sources/Calc/Calc.swift", "public let one = 1\n")
        try fixture.write("Tests/CalcTests/CalcTests.swift", "import Testing\n@Test func one() {}\n")
        try fixture.write(".td-review.yml", "pinned:\n  TD_REVIEW_PLANTED_SECRET: of-the-file\n")
        let base = try fixture.commit("base")
        try fixture.write("Sources/Calc/Calc.swift", "public let one = 2\n")
        let head = try fixture.commit("head")
        let arguments = [
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head, "--tier", "0"
        ]

        for format in ["text", "json", "markdown"] {
            let run = try CLIRun.tdReview(
                arguments + ["--format", format, "--pass-env", "TD_REVIEW_PLANTED_SECRET"],
                adding: ["TD_REVIEW_PLANTED_SECRET": "planted-secret"]
            )
            #expect(run.status == ExitStatus.completed.rawValue)
            #expect(run.stdout.contains("localhost:1/acme/foo"), "\(format): \(run.stdout)")
            #expect(!run.stdout.contains("planted-secret"), "\(format)")
            #expect(run.stdout.contains("TD_REVIEW_PLANTED_SECRET=<TD_REVIEW_PLANTED_SECRET>"), "\(format)")
        }
        let withheld = try CLIRun.tdReview(arguments, adding: ["TD_REVIEW_PLANTED_SECRET": "planted-secret"])
        #expect(withheld.stdout.contains("Invalid manifest: Fatal error: Please set the token"))
        #expect(withheld.stdout.contains("R00, R11 did not build, and builds do not get every variable of your shell"))
        #expect(!withheld.stdout.contains("planted-secret"))
    }
}
