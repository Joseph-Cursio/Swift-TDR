import Foundation
import TDReviewCore

/// SW-1, SW-2, SW-19: reads a Swift Testing event stream file (`swift test
/// --event-stream-output-path F --event-stream-version V`) into normalised outcomes.
public struct SwiftTestingStreamReader: Sendable {
    /// The channel name recorded on a ``RunReading``.
    public static let channel = "swift-testing-event-stream"

    /// Event kinds that carry nothing the outcome needs beyond what is read here (E6).
    static let knownEventKinds: Set<String> = [
        "runStarted", "runEnded", "testStarted", "testEnded", "testSkipped", "testCancelled",
        "testCaseStarted", "testCaseEnded", "testCaseCancelled", "issueRecorded", "valueAttached",
    ]

    public var version: String
    public var locator: FailureSiteLocator?
    /// E119: the runner's module names, back to their targets'.
    public var modules: TestModuleNames
    private var paths: PackagePaths

    /// - Parameters:
    ///   - version: the pinned version the stream was requested at (SW-2).
    ///   - packageRoot: the root of the package that ran, as the runner spells it; paths
    ///     under it are reported relative to it.
    ///   - locator: the arm's inventory, for failure sites (NO-3). Without it every failure
    ///     reads `outside` and `assertion_site` is false.
    ///   - modules: the arm's test targets, for those whose module has another name (E119).
    public init(
        version: String, packageRoot: String?, locator: FailureSiteLocator?, modules: TestModuleNames = .init()
    ) throws {
        guard SwiftTestingStreamVersion.supported.contains(version) else {
            throw StreamFormatError.unsupportedVersion(version)
        }
        self.version = version
        self.paths = PackagePaths(root: packageRoot)
        self.locator = locator
        self.modules = modules
    }

    /// - Parameter stoppedAt: when the watchdog stopped the run (``ProcessOutcome/stoppedAt``), if it did. E111: a
    ///   segment whose run started after it is a test process SwiftPM started once the hung one was killed, killed in
    ///   turn at the watchdog's next scan, so its tests that had started were not running when the run was stopped:
    ///   they read ``UnresolvedReason/notStartedWhenProcessDied``.
    public func read(_ data: Data, stoppedAt: Double? = nil) throws -> RunReading {
        let (segments, unread) = try segments(of: data)
        let mapper = SwiftTestingOutcomeMapper(locator: locator, paths: paths, modules: modules)
        var tests: [TestRunResult] = []
        var processes: [ProcessSegment] = []
        var warnings: [String] = []
        for (index, segment) in segments.enumerated() {
            var listed: Set<String> = []
            let afterStop = stoppedAt.map { stop in segment.startedAt.map { $0 > stop } ?? false } ?? false
            for observation in segment.tests.values {
                guard var result = mapper.result(for: observation, processCompleted: segment.runEnded) else {
                    warnings.append("event stream test ID without a module and function: \(observation.runnerID)")
                    continue
                }
                if afterStop, result.unresolved == .startedWhenProcessDied {
                    result.unresolved = .notStartedWhenProcessDied
                }
                listed.insert(result.key.module)
                if let locator, let file = result.file, !locator.knows(result.key, file: file) {
                    warnings.append(
                        "no inventory entry for \(result.key.description) in \(file): failure site read as outside"
                    )
                }
                tests.append(result)
            }
            processes.append(ProcessSegment(
                index: index,
                modules: Array(listed),
                completed: segment.runEnded,
                testCount: segment.tests.count,
                listedAll: segment.runStarted
            ))
        }
        return RunReading(
            channel: Self.channel,
            channelVersion: version,
            capabilities: SwiftChannelCapabilities.swiftTesting(assertionSite: locator != nil),
            tests: tests,
            processes: processes,
            warnings: warnings,
            unread: unread
        )
    }

    /// E5: splits the file into one segment per test process. A record of another version is a process of a test
    /// target with its own swift-testing (E124): it gives no outcome, and the others' records stand.
    private func segments(of data: Data) throws -> (read: [StreamSegment], unread: UnreadRecords?) {
        let lines = data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        let decoder = JSONDecoder()
        var segments: [StreamSegment] = []
        var current = StreamSegment()
        var touched = false
        var others = UnreadRecordScan()
        for (offset, line) in lines.enumerated() where !line.allSatisfy({ $0 == UInt8(ascii: " ") || $0 == 13 }) {
            let decoded = try? decoder.decode(StreamRecord.self, from: Data(line))
            // Another version's record may have another shape, so its version is looked for by itself too.
            let written = decoded.map(\.version) ?? (try? decoder.decode(StreamRecordVersion.self, from: Data(line)))
            if let found = written?.text, SwiftTestingStreamVersion.majorMinor(found) != version {
                others.add(version: found, record: decoded, line: offset + 1)
                continue
            }
            guard let record = decoded else {
                // A process killed mid-write leaves a partial last line; anything else is corrupt.
                if offset == lines.count - 1 { break }
                throw StreamFormatError.malformedRecord(line: offset + 1)
            }
            let startsProcess = record.kind == "test" || record.payload.kind == "runStarted"
            if startsProcess, current.runStarted {
                segments.append(current)
                current = StreamSegment()
            }
            apply(record, to: &current)
            touched = true
        }
        let unread = others.records(names: modules)
        if touched {
            segments.append(current)
        } else if let unread {
            throw StreamFormatError.versionMismatch(expected: version, found: unread, line: others.firstLine)
        }
        for index in segments.indices {
            segments[index].propagateSuiteEvents()
        }
        return (segments, unread)
    }

    private func apply(_ record: StreamRecord, to segment: inout StreamSegment) {
        let payload = record.payload
        if record.kind == "test" {
            guard let id = payload.id else { return }
            if payload.kind == "function" {
                segment.declare(function: id, at: payload.sourceLocation)
            } else {
                segment.suites[id] = payload.sourceLocation
            }
            return
        }
        switch payload.kind {
        case "runStarted":
            segment.runStarted = true
            segment.startedAt = payload.instant?.since1970

        case "runEnded":
            segment.runEnded = true

        default:
            guard let id = payload.testID else { return }
            if StreamSegment.isFunctionID(id) {
                segment.observe(id) { Self.apply(payload, to: &$0) }
            } else {
                Self.apply(suiteEvent: payload, suite: id, to: &segment)
            }
        }
    }

    private static func apply(_ payload: StreamPayload, to test: inout TestObservation) {
        switch payload.kind {
        case "testStarted":
            test.started = true

        case "testEnded":
            test.ended = true

        case "testSkipped":
            test.skipped = true
            test.skipMessages = payload.messages ?? []

        case "testCancelled", "testCaseCancelled":
            // In 6.4 `Test.cancel()` in a parameterised test cancels its case only (SW-1b).
            test.cancelled = true

        case "issueRecorded":
            guard let issue = payload.issue else {
                test.unknownEvents.append("issueRecorded without an issue")
                return
            }
            test.issues.append(RecordedIssue(issue: issue, messages: payload.messages ?? []))

        default:
            if !knownEventKinds.contains(payload.kind) {
                test.unknownEvents.append(payload.kind)
            }
        }
    }

    private static func apply(suiteEvent payload: StreamPayload, suite: String, to segment: inout StreamSegment) {
        if segment.suites[suite] == nil {
            segment.suites[suite] = .some(nil)
        }
        switch payload.kind {
        case "testSkipped":
            segment.skippedSuites[suite] = payload.messages ?? []

        case "testCancelled":
            segment.cancelledSuites.insert(suite)

        case "issueRecorded":
            if let issue = payload.issue {
                let recorded = RecordedIssue(issue: issue, messages: payload.messages ?? [])
                segment.suiteIssues[suite, default: []].append(recorded)
            }

        default:
            break
        }
    }
}
