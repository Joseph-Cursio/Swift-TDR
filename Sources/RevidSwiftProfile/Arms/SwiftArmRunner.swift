import Foundation
import RevidCore

/// Builds and runs one arm of the matrix in its own workspace (EX-1, EX-9, EX-12, NFR-4,
/// NFR-5), reading results with the profile's readers.
///
/// Swift Testing and XCTest run as separate `swift test` invocations: Swift Testing through
/// the event stream, XCTest with `--parallel` and xUnit in every arm (EX-12). Every test
/// process gets a fresh home and temporary directory and the pinned controls
/// (``SwiftDeterminismControls``). Tests a dead or stopped process left without an outcome are
/// rerun one per process (EX-9, ``isolate(_:)``).
struct SwiftArmRunner {
    static let swiftTesting = "swift-testing"
    static let xctest = "xctest"

    let arm: Arm
    /// The package root inside the arm's workspace.
    let packageRoot: String
    let side: SwiftRevisionAnalysis.Side
    /// The arm's own scratch directory: logs, homes, channel files.
    let workDirectory: String
    let settings: ArmSettings
    let streamVersion: String
    let toolchainLine: String
    private(set) var invocations = 0

    init(
        arm: Arm,
        packageRoot: String,
        side: SwiftRevisionAnalysis.Side,
        workDirectory: String,
        settings: ArmSettings,
        streamVersion: String,
        toolchainLine: String
    ) {
        self.arm = arm
        self.packageRoot = packageRoot
        self.side = side
        self.workDirectory = workDirectory
        self.settings = settings
        self.streamVersion = streamVersion
        self.toolchainLine = toolchainLine
    }

    var paths: PackagePaths { PackagePaths(root: packageRoot) }

    func entries(_ framework: String) -> [InventoryEntry] {
        side.snapshot.entries.filter { $0.framework == framework }
    }

    var channels: [String] {
        var names: [String] = []
        if !entries(Self.swiftTesting).isEmpty {
            names.append("\(SwiftTestingStreamReader.channel) \(streamVersion) (in-process parallel)")
        }
        if !entries(Self.xctest).isEmpty {
            names.append("\(XCTestResultReader.channel) (--parallel: one process per test)")
        }
        return names
    }

    /// Builds the arm and runs every test once (EX-5 phase 1), with EX-9's isolated reruns.
    mutating func run() -> ArmResult {
        let probe = SwiftDeterminismControls.testEnvironment(home: path("probe/home"), temporary: path("probe/tmp"))
        let fingerprint = SwiftToolchain.fingerprint(
            versionLine: toolchainLine, channels: channels, appleLocale: SwiftToolchain.appleLocale(environment: probe)
        )
        if let failed = build(fingerprint: fingerprint) {
            return failed
        }
        var tests: [TestRunResult] = []
        var warnings: [String] = []
        var reruns = 0
        var unreproducedCrash = false
        if !entries(Self.swiftTesting).isEmpty {
            let phase = runSwiftTesting()
            tests += phase.tests
            warnings += phase.warnings
            reruns += phase.reruns
            unreproducedCrash = unreproducedCrash || phase.unreproducedCrash
        }
        if !entries(Self.xctest).isEmpty {
            let phase = runXCTest()
            tests += phase.tests
            warnings += phase.warnings
            reruns += phase.reruns
        }
        return ArmResult(
            arm: arm,
            status: .ran,
            tests: tests,
            channels: channels,
            fingerprint: fingerprint,
            isolatedReruns: reruns,
            unreproducedCrash: unreproducedCrash,
            warnings: warnings
        )
    }

    /// Builds the arm: `nil` when it built, else the arm's result. EX-4's repair is not built,
    /// so a failed build makes every cell of the arm DNC(target).
    private func build(fingerprint: EnvironmentFingerprint) -> ArmResult? {
        let build: ProcessOutcome
        do {
            build = try SupervisedProcess.run(ProcessRequest(
                executable: "swift",
                arguments: ["build", "--build-tests"],
                environment: ProcessInfo.processInfo.environment,
                directory: packageRoot,
                logPath: path("build.log"),
                inactivityTimeout: settings.buildInactivity
            ))
        } catch {
            let detail = error.localizedDescription
            return ArmResult(arm: arm, status: .infra, statusDetail: detail, fingerprint: fingerprint)
        }
        guard build.termination.succeeded, !build.timedOut else {
            let detail = build.timedOut
                ? "the build printed nothing for \(Int(settings.buildInactivity)) s and was stopped"
                : "swift build --build-tests failed"
            let text = BuildDiagnostics.plain(read(build.logPath))
            return ArmResult(
                arm: arm,
                status: .buildFailed,
                statusDetail: detail,
                fingerprint: fingerprint,
                buildLog: CellResult.boundedLog(paths.scrub(text)),
                buildDiagnostics: BuildDiagnostics.errors(in: text, paths: paths)
            )
        }
        return nil
    }

    /// EX-5 phase 2: runs each of `tests` alone `times` more times, each run in a fresh process
    /// of its channel, so one test's crash cannot take another's repeat with it and a crash
    /// counts as a red run. Returns one list of results per repetition.
    mutating func repeated(_ tests: [PendingTest], times: Int) -> [[TestRunResult]] {
        (0..<max(0, times)).map { _ in
            tests.map { test in
                test.result(runAlone(test, framework: framework(of: test.key)).cell)
            }
        }
    }

    /// The framework of the inventory entry `key` names (Swift Testing when none does).
    func framework(of key: TestKey) -> String {
        let entry = side.snapshot.entries.first { entry in
            entry.key.module == key.module && entry.key.suitePath == key.suitePath && entry.key.name == key.name
        }
        return entry?.framework ?? Self.swiftTesting
    }

    // MARK: - Invocations

    /// Runs one `swift test` with a fresh home and temporary directory and the watchdog.
    mutating func swiftTest(_ arguments: [String], channelFile: String) -> Invocation {
        invocations += 1
        let directory = path("runs/\(invocations)")
        let home = FilePath.join(directory, "home")
        let temporary = FilePath.join(directory, "tmp")
        try? FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(atPath: temporary, withIntermediateDirectories: true)
        let channel = FilePath.join(directory, channelFile)
        let log = FilePath.join(directory, "console.txt")
        let request = ProcessRequest(
            executable: "swift",
            arguments: ["test", "--skip-build"] + arguments.map { $0 == Self.channelPlaceholder ? channel : $0 },
            environment: SwiftDeterminismControls.testEnvironment(home: home, temporary: temporary),
            directory: packageRoot,
            logPath: log,
            inactivityTimeout: settings.watchdog,
            activityPaths: [channel]
        )
        return Invocation(outcome: try? SupervisedProcess.run(request), channelFile: channel, logPath: log)
    }

    static let channelPlaceholder = "<channel-file>"

    mutating func swiftTestingRun(filters: [String]) -> SwiftTestRun {
        let arguments = [
            "--disable-xctest", "--event-stream-output-path", Self.channelPlaceholder,
            "--event-stream-version", streamVersion,
        ] + filters.flatMap { ["--filter", $0] }
        let invocation = swiftTest(arguments, channelFile: "events.jsonl")
        let (outcome, channel, log) = (invocation.outcome, invocation.channelFile, invocation.logPath)
        var warnings: [String] = []
        var reading: RunReading?
        if let data = FileManager.default.contents(atPath: channel) {
            do {
                let reader = try SwiftTestingStreamReader(
                    version: streamVersion, packageRoot: packageRoot, locator: side.locator
                )
                reading = try reader.read(data)
                warnings += reading?.warnings ?? []
            } catch {
                warnings.append("the event stream could not be read: \(error.localizedDescription)")
            }
        }
        return SwiftTestRun(
            outcome: outcome ?? ProcessOutcome(termination: .exited(-1), timedOut: false, logPath: log),
            reading: reading,
            console: paths.scrub(read(log)),
            warnings: warnings
        )
    }

    mutating func xctestRun(filters: [String]) -> SwiftTestRun {
        let arguments = ["--parallel", "--disable-swift-testing", "--xunit-output", Self.channelPlaceholder]
            + filters.flatMap { ["--filter", $0] }
        let invocation = swiftTest(arguments, channelFile: "xunit.xml")
        let (outcome, channel, log) = (invocation.outcome, invocation.channelFile, invocation.logPath)
        let console = read(log)
        var warnings: [String] = []
        var reading: RunReading?
        if let data = FileManager.default.contents(atPath: channel) {
            do {
                reading = try XCTestResultReader(packageRoot: packageRoot, locator: side.locator)
                    .read(xunit: data, console: console)
                warnings += reading?.warnings ?? []
            } catch {
                warnings.append("the xUnit file could not be read: \(error.localizedDescription)")
            }
        }
        return SwiftTestRun(
            outcome: outcome ?? ProcessOutcome(termination: .exited(-1), timedOut: false, logPath: log),
            reading: reading,
            console: paths.scrub(console),
            warnings: warnings
        )
    }

    func path(_ relative: String) -> String {
        let full = FilePath.join(workDirectory, relative)
        try? FileManager.default.createDirectory(atPath: FilePath.parent(full), withIntermediateDirectories: true)
        return full
    }

    func read(_ path: String) -> String {
        FileManager.default.contents(atPath: path).flatMap { String(bytes: $0, encoding: .utf8) } ?? ""
    }
}
