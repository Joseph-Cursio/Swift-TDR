import Foundation
import TDReviewCore
import Testing

/// What one run of the built `td-review` binary produced.
struct CLIRun {
    var status: Int32
    var stdout: String
    var stderr: String

    /// Runs the `td-review` executable built next to the test bundle with `arguments`, or `binary`
    /// when given (the planted suite's `TD_REVIEW_BIN`, E96), and `adding` beside this process's environment.
    /// Standard error goes to `stderrURL` while it runs.
    static func tdReview(
        _ arguments: [String],
        binary given: URL? = nil,
        adding environment: [String: String] = [:],
        stderrURL: URL = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-cli-stderr-\(UUID().uuidString)")
    ) throws -> Self {
        let process = Process()
        // Unwrapped into a non-optional first: assigned straight to the optional
        // `executableURL`, #require would infer `URL?` and check nothing.
        let binary: URL = try #require(given ?? binaryURL(), "build the TD-Review executable first (swift build)")
        process.executableURL = binary
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        let outputPipe = Pipe()
        FileManager.default.createFile(atPath: stderrURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: stderrURL) }
        let stderrHandle = try FileHandle(forWritingTo: stderrURL)
        process.standardOutput = outputPipe
        process.standardError = stderrHandle
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let output = outputPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try stderrHandle.close()
        return Self(
            status: process.terminationStatus,
            stdout: String(bytes: output, encoding: .utf8) ?? "",
            stderr: (try? String(contentsOf: stderrURL, encoding: .utf8)) ?? ""
        )
    }

    /// The `td-review` binary in the build products directory that holds the test bundle, else in
    /// `.build/debug` of this package.
    private static func binaryURL() -> URL? {
        let bundleDirectories = Bundle.allBundles
            .map(\.bundleURL)
            .filter { $0.pathExtension == "xctest" }
            .map { $0.deletingLastPathComponent() }
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let candidates = bundleDirectories + [packageRoot.appendingPathComponent(".build/debug")]
        return candidates
            .map { $0.appendingPathComponent("td-review") }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}

/// RP-8 exit codes of the `td-review` binary (findings 15, 31; D23).
@Suite("TD-Review exit codes: usage and config errors exit 2, help and version exit 0 (RP-8)")
struct CLIExitCodeTests {
    @Test("Usage errors exit 2 with ArgumentParser's message", arguments: [
        ["classify", "--format", "xml"],
        ["classify", "--bogus"],
        ["classify", "--base"],
        ["no-such-command"],
    ])
    func usageErrors(arguments: [String]) throws {
        let run = try CLIRun.tdReview(arguments)
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stderr.contains("Error:"))
        #expect(run.stdout.isEmpty)
    }

    @Test("A pull request's number is answered with how to check it; another word is only named (#70)", arguments: [
        ("12", 12), ("#7", 7), ("https://github.com/owner/name/pull/12/files", 12), ("github.com/o/n/pull/12#top", 12),
        ("0", nil), ("12a", nil), ("main", nil), ("../pull/7/Package", nil), ("/Users/me/work/pull/12", nil), ("", nil),
    ] as [(String, Int?)])
    func pullRequestAdvice(word: String, number: Int?) throws {
        for command in ["pr", "classify"] {
            let run = try CLIRun.tdReview([command, word])
            #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
            #expect(run.stdout.isEmpty)
            let advice = number.map {
                ". To check a GitHub pull request, check it out first (gh pr checkout \($0)), then run "
                    + "td-review \(command)"
            }
            #expect(run.stderr.hasPrefix("Error: Unexpected argument '\(word)'\(advice ?? "")\n"))
        }
    }

    @Test("A mistyped option is named, also with a number after it (#70)", arguments: [
        ["pr", "--watchdg", "300"], ["classify", "--bse", "12"], ["pr", "12", "--watchdg", "300"],
    ])
    func mistypedOption(arguments: [String]) throws {
        let run = try CLIRun.tdReview(arguments)
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stderr.contains("Unknown option '--"))
        #expect(!run.stderr.contains("gh pr checkout"))
    }

    @Test("--pass-env takes the name of a variable that is set, and never repeats its argument (NFR-13)", arguments: [
        "planted-secret", "A=planted-secret", "",
    ])
    func passedVariable(name: String) throws {
        let run = try CLIRun.tdReview(
            ["pr", "--pass-env", "TD_REVIEW_SET", "--pass-env", name], adding: ["TD_REVIEW_SET": "1"]
        )
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stderr.contains("argument 2 of --pass-env is not the name of a variable that is set"))
        #expect(!run.stderr.contains("planted-secret"))
        // NFR-9's warning stands before a run, not before a refusal.
        #expect(!run.stderr.contains("warning:"))
    }

    @Test("--help and --version still exit 0", arguments: [
        ["--help"], ["--version"], ["classify", "--help"], ["help", "classify"],
    ])
    func helpAndVersion(arguments: [String]) throws {
        let run = try CLIRun.tdReview(arguments)
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(!run.stdout.isEmpty)
    }

    @Test("D23: a package path with no Package.swift at either revision exits 2 and says so (finding 20)")
    func missingManifest() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Tests/LibTests/A.swift", "// a")
        try fixture.commit("init")

        let run = try CLIRun.tdReview([
            "classify", "--package-path", fixture.root.appendingPathComponent("Tests").path,
            "--base", "HEAD", "--head", "HEAD",
        ])
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stderr == "error: no Package.swift at Tests in base or head (D23)\n")
        #expect(run.stdout.isEmpty)
    }

    @Test("A git error still exits 2, and a normal run exits 0 with the version line (RP-1)")
    func gitErrorAndSuccess() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", "let package = Package(name: \"P\", targets: [])")
        try fixture.commit("init")

        let notGit = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-not-git-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: notGit, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: notGit) }
        let bad = try CLIRun.tdReview(["classify", "--package-path", notGit.path, "--base", "HEAD", "--head", "HEAD"])
        #expect(bad.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(bad.stderr.hasPrefix("error: git "))

        let package = fixture.root.path
        let good = try CLIRun.tdReview(["classify", "--package-path", package, "--base", "HEAD", "--head", "HEAD"])
        #expect(good.status == ExitStatus.completed.rawValue)
        #expect(good.stdout.hasPrefix("td-review 0.1.0-dev · profile swift 0.1.0-dev\nbase: "))
        #expect(good.stdout.contains("· targets read from Package.swift without running it (D19)\n"))
    }

    @Test("D24: a bad --base or --head names the option and value, with git's message on a second line",
          arguments: ["--base", "--head"])
    func badRevisionNamesOption(option: String) throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", "let package = Package(name: \"P\", targets: [])")
        try fixture.commit("init")

        var arguments = ["classify", "--package-path", fixture.root.path, "--base", "HEAD", "--head", "HEAD"]
        let valueIndex = try #require(arguments.firstIndex(of: option)) + 1
        arguments[valueIndex] = "nosuchrev"
        let run = try CLIRun.tdReview(arguments)
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        let lines = run.stderr.split(separator: "\n").map(String.init)
        #expect(lines.first == "error: \(option) 'nosuchrev' does not name a commit")
        #expect(lines.count >= 2)
        #expect(lines.dropFirst().first?.isEmpty == false)
        #expect(!run.stderr.contains("rev-parse"))
        #expect(run.stdout.isEmpty)
    }

    @Test("D24: an empty --base or --head is a usage error that names the option", arguments: ["--base", "--head"])
    func emptyRevisionRejected(option: String) throws {
        let run = try CLIRun.tdReview(["classify", option, ""])
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stderr.contains("\(option) needs a revision; the value is empty"))
        #expect(run.stdout.isEmpty)
    }

    @Test("D24: base and head at the same commit give a warning, in text and JSON")
    func sameCommitWarning() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", "let package = Package(name: \"P\", targets: [])")
        let first = try fixture.commit("init")
        try fixture.write("README.md", "x")
        try fixture.commit("second")

        let package = fixture.root.path
        let same = try CLIRun.tdReview(["classify", "--package-path", package, "--base", first, "--head", "HEAD~1"])
        #expect(same.status == ExitStatus.completed.rawValue)
        #expect(same.stdout.contains("\nwarning: \(ClassificationDisclosures.sameCommit)\n"))
        let json = try CLIRun.tdReview([
            "classify", "--package-path", package, "--base", "HEAD", "--head", "HEAD", "--format", "json",
        ])
        #expect(json.stdout.contains("base and head are the same commit"))

        let different = try CLIRun.tdReview(["classify", "--package-path", package, "--base", first, "--head", "HEAD"])
        #expect(!different.stdout.contains("same commit"))
    }

    @Test("D24: the --all help says it affects text only")
    func allHelpSaysTextOnly() throws {
        let run = try CLIRun.tdReview(["classify", "--help"])
        let help = run.stdout.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(help.contains("Text only: list support-affected rows one by one, and unchanged rows too"))
        #expect(help.contains("JSON always lists every row"))
    }

    @Test("td-review pr: an unknown tier or a non-positive watchdog is a usage error", arguments: [
        ["pr", "--tier", "3"], ["pr", "--watchdog", "0"], ["pr", "--repeat", "0"],
    ])
    func prUsageErrors(arguments: [String]) throws {
        let run = try CLIRun.tdReview(arguments)
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stdout.isEmpty)
    }

    @Test("td-review pr refuses a tier outside 0–2 and fewer than one repair round, exit 2")
    func prBadTierAndRounds() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", "let package = Package(name: \"P\", targets: [])")
        try fixture.commit("init")
        let common = ["pr", "--package-path", fixture.root.path, "--base", "HEAD", "--head", "HEAD"]
        let tier = try CLIRun.tdReview(common + ["--tier", "3"])
        #expect(tier.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(tier.stderr.contains("--tier must be 0, 1 or 2"))
        let rounds = try CLIRun.tdReview(common + ["--repair-rounds", "0"])
        #expect(rounds.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(rounds.stderr.contains("--repair-rounds must be at least 1"))
    }

    @Test("EX-10: --resolution-cutoff takes a real YYYY-MM-DD date; anything else exits 2 and says so",
          arguments: ["2025-3-14", "2025-02-30", "14-03-2025", "2025-03-14T00:00", "yesterday", ""])
    func prBadResolutionCutoff(value: String) throws {
        let run = try CLIRun.tdReview(["pr", "--resolution-cutoff", value])
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stderr.contains("--resolution-cutoff must be a date written YYYY-MM-DD"))
        #expect(run.stdout.isEmpty)
    }

    @Test("IN-3, D17: with the default head, a dirty tracked tree exits 2 and names the paths",
          arguments: ["classify", "pr"])
    func dirtyTreeRefused(command: String) throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", "let package = Package(name: \"P\", targets: [])")
        try fixture.write("Tests/LibTests/A.swift", "// a")
        try fixture.commit("init")
        try fixture.write("Tests/LibTests/A.swift", "// a, edited")

        let run = try CLIRun.tdReview([command, "--package-path", fixture.root.path, "--base", "HEAD"])
        #expect(run.status == ExitStatus.usageOrConfigError.rawValue)
        #expect(run.stderr.contains("uncommitted changes (IN-3)"))
        #expect(run.stderr.contains("\n  Tests/LibTests/A.swift\n"))
        #expect(run.stdout.isEmpty)
    }

    @Test("D17: an explicit --head skips the dirty-tree check")
    func explicitHeadSkipsDirtyCheck() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", "let package = Package(name: \"P\", targets: [])")
        try fixture.write("Tests/LibTests/A.swift", "// a")
        try fixture.commit("init")
        try fixture.write("Tests/LibTests/A.swift", "// a, edited")

        let run = try CLIRun.tdReview([
            "classify", "--package-path", fixture.root.path, "--base", "HEAD", "--head", "HEAD",
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(!run.stderr.contains("IN-3"))
    }

    @Test("td-review clean exits 0 and says how many run directories it removed (NFR-7)")
    func clean() throws {
        // A temporary directory of its own: in the real one it would stop and remove the user's runs (E135).
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-cli-clean-\(UUID().uuidString)")
        let run = folder.appendingPathComponent("td-review-arms/DEAD")
        try FileManager.default.createDirectory(at: run, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let environment = ["DIRHELPER_USER_DIR_SUFFIX": folder.lastPathComponent, "TMPDIR": folder.path + "/"]
        let dry = try CLIRun.tdReview(["clean", "--dry-run"], adding: environment)
        try #require(dry.stdout.contains("\(folder.lastPathComponent)/td-review-arms"), "\(dry.stdout)")
        #expect(dry.stdout.contains("would remove 1 run directory from "))

        let cleaned = try CLIRun.tdReview(["clean"], adding: environment)
        #expect(cleaned.status == ExitStatus.completed.rawValue)
        #expect(cleaned.stdout.contains("\nremoved 1 run directory from "))
        #expect(!FileManager.default.fileExists(atPath: run.path))
    }
}
