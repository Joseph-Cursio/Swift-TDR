import Foundation
import TDReviewCore

/// Builds and runs one arm of the matrix in its own workspace (EX-1, EX-9, EX-12, NFR-4,
/// NFR-5), reading results with the profile's readers.
///
/// Swift Testing and XCTest run as separate `swift test` invocations: Swift Testing through
/// the event stream, XCTest with `--parallel` and xUnit in every arm (EX-12). Every test
/// process gets a fresh home and temporary directory and the pinned controls
/// (``SwiftDeterminismControls``). Tests a dead or stopped process left without an outcome are
/// rerun (EX-9, E101: ``CrashAttribution/attribute(_:split:alone:together:)``).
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
    /// NFR-1, E89: the run's scratch scrub, applied before a console is bounded (NO-2).
    let scrubber: RunPathScrubber?
    /// NFR-15, SM-8 (E94): times each test process; its readings go only to ``timing``.
    let clock: RunClock
    /// EX-10, E102: the run's one locale reading, which the fingerprint gives.
    let locale: LocaleReading
    /// E156: called when the runner begins a step: a run of the tests, or reruns.
    var onStep: (@Sendable (RunStep) -> Void)?
    var announced: RunStep?
    private(set) var invocations = 0
    /// E109: the first test keychain setup that failed in this arm, and whether the pipeline took it.
    private var keychainFailure: String?
    private var keychainFailureTaken = false
    /// E109: the arm's one warning about its test keychain, the first time a phase asks after a setup
    /// failed in any of its processes (a main run, a rerun, a selection run or a repeat); empty otherwise.
    mutating func takeKeychainWarning() -> [String] {
        guard let keychainFailure, !keychainFailureTaken else {
            return []
        }
        keychainFailureTaken = true
        return [keychainFailure]
    }

    /// E94: the processes' wall seconds since the pipeline last took them (``takeTiming()``).
    private(set) var timing = TestProcessTiming()
    /// What the next process is for; the runner's own phases set it.
    var activity = TestProcessTiming.Activity.run
    /// E101: Swift Testing rerun processes left in the current ``run(selection:preassigned:)`` call,
    /// shared by its EX-2 batches.
    var rerunProcessesLeft = 0
    /// E121: the call's overtime left, shared by its channels and batches.
    var overtimeLeft = RerunOvertime.zero
    /// EX-2: the most bytes one selection `--filter` may have (``SwiftTestFilter/batchLimit``;
    /// tests set less to split a small selection, E104).
    var filterBatchLimit = SwiftTestFilter.batchLimit

    init(
        arm: Arm,
        packageRoot: String,
        side: SwiftRevisionAnalysis.Side,
        workDirectory: String,
        settings: ArmSettings,
        streamVersion: String,
        toolchainLine: String,
        scrubber: RunPathScrubber? = nil,
        clock: RunClock = .monotonic,
        locale: LocaleReading = .notConfigured
    ) {
        self.arm = arm
        self.packageRoot = packageRoot
        self.side = side
        self.workDirectory = workDirectory
        self.settings = settings
        self.streamVersion = streamVersion
        self.toolchainLine = toolchainLine
        self.scrubber = scrubber
        self.clock = clock
        self.locale = locale
    }

    /// E94: the processes timed since the last call, which starts a new tally.
    mutating func takeTiming() -> TestProcessTiming {
        defer { timing = TestProcessTiming() }
        return timing
    }

    var paths: PackagePaths { PackagePaths(root: packageRoot, run: scrubber) }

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

    /// EX-10, E102: the arm's fingerprint; its locale is the run's one probe reading.
    func fingerprint() -> EnvironmentFingerprint {
        SwiftToolchain.fingerprint(
            versionLine: toolchainLine, channels: channels, locale: locale,
            configured: settings.describedVariables
        )
    }

    /// Runs the arm's tests once (EX-5 phase 1) with EX-9's reruns: the whole tree, or only
    /// `selection` (EX-2). Swift Testing's reruns share one budget of rerun processes (E101). Tests in
    /// `preassigned` already have a cell (DNC, HARNESS-INCOMPATIBLE) and are never run; another test with
    /// the name of one, in another file, is (E119). Each EX-2
    /// batch's candidates are the tests its own patterns select (E104), so a batch with no readable
    /// results leaves only those pending.
    ///
    /// - Parameter step: what the run is for, `.testing` unless given (E156).
    mutating func run(
        selection: TestSelection?, preassigned: [TestRunResult], step: RunStep? = nil
    ) -> ChannelPhase {
        var phases: [ChannelPhase] = []
        announced = nil
        rerunProcessesLeft = max(2, settings.rerunProcessLimit)
        overtimeLeft = settings.overtime
        let allEntries = side.snapshot.entries
        let assigned = Set(preassigned.map(\.placed))
        let candidates = { (framework: String, batch: FilterBatch?) in
            allEntries.filter { entry in
                let test = PendingTest(entry)
                return entry.framework == framework && !assigned.contains(test.placed)
                    && (batch?.contains(test.key, file: entry.file, line: entry.span.start) ?? true)
            }
        }
        for framework in [Self.swiftTesting, Self.xctest] where !entries(framework).isEmpty {
            let batches: [FilterBatch?] = selection.map { $0.batches(framework, limit: filterBatchLimit) } ?? [nil]
            for batch in batches {
                let own = candidates(framework, batch)
                announce(step ?? .testing(arm))
                phases.append(
                    framework == Self.xctest
                        ? runXCTest(filter: batch?.filter, candidates: own)
                        : runSwiftTesting(filter: batch?.filter, candidates: own)
                )
            }
        }
        return Self.combined(phases)
    }

    /// The channels' and batches' phases as one, with one warning per reason for the tests of all of them that read
    /// INFRA for another swift-testing (E124).
    static func combined(_ phases: [ChannelPhase]) -> ChannelPhase {
        var total = ChannelPhase()
        for phase in phases {
            total.absorb(phase)
        }
        total.warnings += UnreadStream.warnings(for: total.tests)
        return total
    }

    /// EX-5 phase 2: runs each of `tests` alone `times` more times, each run in a fresh process
    /// of its channel, so one test's crash cannot take another's repeat with it and a crash
    /// counts as a red run. Returns one list of results per repetition.
    mutating func repeated(_ tests: [PendingTest], times: Int) -> [[TestRunResult]] {
        let previous = activity
        activity = .repeated
        defer { activity = previous }
        return (0..<max(0, times)).map { _ in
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

    /// Runs one `swift test` with a fresh home (and on macOS that home's own keychain, E109) and
    /// temporary directory and the watchdog, and times it for `framework`'s channel (E94).
    mutating func swiftTest(_ arguments: [String], channelFile: String, framework: String) -> Invocation {
        invocations += 1
        let directory = path("runs/\(invocations)")
        let home = FilePath.join(directory, "home")
        let temporary = FilePath.join(directory, "tmp")
        try? FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(atPath: temporary, withIntermediateDirectories: true)
        let channel = FilePath.join(directory, channelFile)
        let log = FilePath.join(directory, "console.txt")
        let environment = SwiftDeterminismControls.testEnvironment(
            home: home, temporary: temporary, configured: settings.testVariables
        )
        // E94: the keychain's setup (E109) is booked with the process it serves.
        let start = clock.now()
        if let failure = TestKeychain.prepare(home: home, environment: environment, logDirectory: directory),
           keychainFailure == nil {
            keychainFailure = failure
        }
        let request = ProcessRequest(
            executable: "swift",
            arguments: ["test", "--skip-build"] + SwiftWorkspace.buildSystem
                + arguments.map { $0 == Self.channelPlaceholder ? channel : $0 },
            environment: environment,
            directory: packageRoot,
            logPath: log,
            inactivityTimeout: settings.watchdog,
            activityPaths: [channel],
            activityDirectories: [Self.liveStreams(temporary: temporary)]
        )
        let outcome = try? SupervisedProcess.run(request)
        timing.record(clock.elapsed(since: start), channel: framework, activity: activity)
        return Invocation(outcome: outcome, channelFile: channel, logPath: log)
    }

    static let channelPlaceholder = "<channel-file>"

    /// E110: under `--build-system swiftbuild` SwiftPM writes the channel file and the console only when
    /// `swift test` exits; while it runs, each test target's helper writes its events to
    /// `$TMPDIR/swiftpm-test-output-.XXXXXX/event-stream-N-<target>.jsonl` (`TMPDIR` is the process's own).
    static func liveStreams(temporary: String) -> ActivityDirectory {
        ActivityDirectory(root: temporary, subdirectoryPrefix: "swiftpm-test-output-")
    }

    mutating func swiftTestingRun(filters: [String]) -> SwiftTestRun {
        let arguments = [
            "--disable-xctest", "--event-stream-output-path", Self.channelPlaceholder,
            "--event-stream-version", streamVersion,
        ] + filters.flatMap { ["--filter", $0] }
        return swiftTestingRun(
            of: swiftTest(arguments, channelFile: "events.jsonl", framework: Self.swiftTesting)
        )
    }

    /// What a Swift Testing process left in its channel file and on its console.
    func swiftTestingRun(of invocation: Invocation) -> SwiftTestRun {
        let (outcome, channel, log) = (invocation.outcome, invocation.channelFile, invocation.logPath)
        let (data, console) = (FileManager.default.contents(atPath: channel), read(log))
        var warnings: [String] = []
        var reading: RunReading?
        var others: UnreadRecords?
        var isBroken = false
        if let data {
            do {
                let reader = try SwiftTestingStreamReader(
                    version: streamVersion, packageRoot: packageRoot, locator: side.locator,
                    modules: side.moduleNames
                )
                reading = try reader.read(data, stoppedAt: outcome?.stoppedAt)
                warnings += reading?.warnings ?? []
                others = reading?.unread
            } catch let StreamFormatError.versionMismatch(_, found, _) {
                others = found
            } catch {
                isBroken = true
                warnings.append("the event stream could not be read: \(error.localizedDescription)")
            }
        }
        return SwiftTestRun(
            outcome: outcome ?? ProcessOutcome(termination: .exited(-1), timedOut: false, logPath: log),
            reading: reading,
            console: paths.scrub(console),
            warnings: warnings,
            // A process killed while it wrote can break a line, so its tests are rerun whatever else shows (E101).
            unread: isBroken ? nil : UnreadStream(
                run: outcome, wroteStream: data != nil, found: others, console: console,
                requested: streamVersion
            )
        )
    }

    mutating func xctestRun(filters: [String]) -> SwiftTestRun {
        let arguments = ["--parallel", "--disable-swift-testing", "--xunit-output", Self.channelPlaceholder]
            + filters.flatMap { ["--filter", $0] }
        let invocation = swiftTest(arguments, channelFile: "xunit.xml", framework: Self.xctest)
        let (outcome, channel, log) = (invocation.outcome, invocation.channelFile, invocation.logPath)
        let console = read(log)
        var warnings: [String] = []
        var reading: RunReading?
        var unexplained: Set<String> = []
        if let data = FileManager.default.contents(atPath: channel) {
            do {
                var reader = XCTestResultReader(packageRoot: packageRoot, locator: side.locator, run: scrubber)
                reader.modules = side.moduleNames
                let read = try reader.readWithGaps(xunit: data, console: console)
                (reading, unexplained) = (read.reading, read.unexplained)
                warnings += reading?.warnings ?? []
            } catch {
                warnings.append("the xUnit file could not be read: \(error.localizedDescription)")
            }
        }
        return SwiftTestRun(
            outcome: outcome ?? ProcessOutcome(termination: .exited(-1), timedOut: false, logPath: log),
            reading: reading,
            console: paths.scrub(console),
            warnings: warnings,
            unexplained: unexplained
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
