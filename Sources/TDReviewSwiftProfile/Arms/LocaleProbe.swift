import Foundation
import TDReviewCore

/// EX-10, §12.6 (E102): the fingerprint's locale, read once per run by a probe process started the
/// way a test process is: `td-review locale-probe <file>` in the tests' environment
/// (``SwiftDeterminismControls/testEnvironment(home:temporary:configured:)``) with `.td-review.yml`'s
/// pinned variables, a home and temporary directory of its own, and the supervisor's inactivity limit.
///
/// The probe writes `Locale.current`, how a default decimal formatter writes 1234.5, and the
/// AppleLanguages / AppleLocale values the test runners' own preferences domains set (its process
/// name differs from theirs). The parent validates and escapes everything it reads; no path, PID or
/// time enters a reading (NFR-1).
public enum LocaleProbe {
    /// The hidden subcommand of the `td-review` executable that runs the probe.
    public static let subcommand = "locale-probe"

    /// Seconds the probe may show no progress before the supervisor stops it.
    static let timeout = 10.0

    /// SwiftPM 6.4's test runners and their preferences domains, from the EnvProbe captures'
    /// `bundleIdentifier` (XCTest's `xctest` tool) and `processName` (Swift Testing's
    /// `swiftpm-testing-helper`, which has no bundle identifier).
    static let runnerDomains: [(channel: String, domain: String)] = [
        ("XCTest", "com.apple.dt.xctest.tool"),
        ("Swift Testing", "swiftpm-testing-helper"),
    ]

    /// The preference keys `Locale.current` follows.
    static let keys = ["AppleLanguages", "AppleLocale"]

    static let unreadable = "the probe's output could not be read"

    /// The probe process's side: writes ``LocaleProbeReport`` to `path` as sorted-key JSON, atomically.
    ///
    /// - Throws: the encoder's or the file system's error.
    public static func write(to path: String) throws {
        let report = LocaleProbeReport(
            identifier: Locale.current.identifier, sample: sample(NumberFormatter()),
            runnerSettings: runnerSettings()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(report).write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    /// 1234.5 as `formatter` writes it in decimal style. Its locale is left as given, so a default
    /// formatter writes it the way a default formatter in a test does.
    static func sample(_ formatter: NumberFormatter) -> String {
        formatter.numberStyle = .decimal
        return formatter.string(from: 1_234.5) ?? ""
    }

    /// The runners' own AppleLanguages / AppleLocale values for the current user, for any host and
    /// for this host, sorted (NFR-1); empty off Darwin.
    static func runnerSettings() -> [LocaleRunnerSetting] {
        #if canImport(Darwin)
        var settings: [LocaleRunnerSetting] = []
        for (_, domain) in runnerDomains {
            for key in keys {
                for (host, thisHost) in [(kCFPreferencesAnyHost, false), (kCFPreferencesCurrentHost, true)] {
                    let value = CFPreferencesCopyValue(
                        key as CFString, domain as CFString, kCFPreferencesCurrentUser, host
                    )
                    if let value {
                        settings.append(LocaleRunnerSetting(
                            domain: domain, key: key, thisHost: thisHost, value: rendered(value)
                        ))
                    }
                }
            }
        }
        return settings.sorted()
        #else
        []
        #endif
    }

    #if canImport(Darwin)
    /// A preference value as text: a string as itself, an array of strings as `(a, b)` in stored
    /// order, anything else by its type name only (never `String(describing:)`, which can print an
    /// address, NFR-1).
    static func rendered(_ value: CFTypeRef) -> String {
        if CFGetTypeID(value) == CFStringGetTypeID(), let string = value as? String {
            return string
        }
        if CFGetTypeID(value) == CFArrayGetTypeID(), let array = value as? [AnyObject] {
            let strings = array.compactMap { element -> String? in
                CFGetTypeID(element) == CFStringGetTypeID() ? element as? String : nil
            }
            if strings.count == array.count {
                return "(" + strings.joined(separator: ", ") + ")"
            }
        }
        let type = CFCopyTypeIDDescription(CFGetTypeID(value)).map { $0 as String } ?? "unknown"
        return "(not text: \(type))"
    }
    #endif

    /// The parent's side: runs the probe as `launch` says in `directory`, under the test environment
    /// with `configured`'s variables, and judges what it wrote.
    static func run(
        _ launch: LocaleProbeLaunch, directory: String, configured: [String: String], timeout: Double = timeout
    ) -> LocaleReading {
        switch launch {
        case .notConfigured:
            return .notConfigured

        case .executableNotFound:
            return .failed("TD-Review's own executable could not be found")

        case .command(let command):
            return probe(command, directory: directory, configured: configured, timeout: timeout)
        }
    }

    private static func probe(
        _ command: [String], directory: String, configured: [String: String], timeout: Double
    ) -> LocaleReading {
        guard let executable = command.first else {
            return .failed("the probe could not be started")
        }
        let home = FilePath.join(directory, "home")
        let temporary = FilePath.join(directory, "tmp")
        try? FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(atPath: temporary, withIntermediateDirectories: true)
        let output = FilePath.join(directory, "locale.json")
        let request = ProcessRequest(
            executable: executable,
            arguments: Array(command.dropFirst()) + [output],
            environment: SwiftDeterminismControls.testEnvironment(
                home: home, temporary: temporary, configured: configured
            ),
            directory: directory,
            logPath: FilePath.join(directory, "console.txt"),
            inactivityTimeout: timeout
        )
        guard let outcome = try? SupervisedProcess.run(request) else {
            return .failed("the probe could not be started")
        }
        let report = contents(output)
            .flatMap { try? JSONDecoder().decode(LocaleProbeReport.self, from: $0) }
            .flatMap(validated)
        if let report, outcome.termination == .exited(0) {
            return .read(report)
        }
        if outcome.timedOut {
            return .failed("the probe showed no progress for \(seconds(timeout)) s and was stopped")
        }
        switch outcome.termination {
        case .exited(let status) where status != 0:
            return .failed("the probe exited with status \(status)")

        case .signalled(let signal):
            return .failed("the probe was stopped by signal \(signal)")

        default:
            return .failed(unreadable)
        }
    }

    /// The largest probe file the parent reads; the probe writes at most a few KB.
    static let maximumFileSize = 65_536

    /// The file at `path`, or `nil` when it cannot be read or is longer than ``maximumFileSize``
    /// (read up to one byte past it, never whole).
    static func contents(_ path: String) -> Data? {
        guard let handle = FileHandle(forReadingAtPath: path) else {
            return nil
        }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maximumFileSize + 1), data.count <= maximumFileSize else {
            return nil
        }
        return data
    }

    /// `10` for 10.0, `0.5` for 0.5.
    private static func seconds(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }

    /// What the parent keeps of a decoded report: the identifier (1–256 scalars) and sample (1–64)
    /// escaped, the settings of the runner domains and keys only, each value escaped and cut to 256
    /// scalars, re-sorted (NFR-1); `nil` when the identifier or sample is out of bounds or two kept
    /// settings name the same domain, key and host (the probe writes each at most once, so at most
    /// ``runnerDomains`` × ``keys`` × 2 settings are kept).
    static func validated(_ report: LocaleProbeReport) -> LocaleProbeReport? {
        let identifierLength = report.identifier.unicodeScalars.count
        let sampleLength = report.sample.unicodeScalars.count
        guard (1...256).contains(identifierLength), (1...64).contains(sampleLength) else {
            return nil
        }
        let domains = Set(runnerDomains.map(\.domain))
        let settings = report.runnerSettings
            .filter { domains.contains($0.domain) && keys.contains($0.key) }
            .map { setting in
                var kept = setting
                kept.value = bounded(setting.value)
                return kept
            }
        let names = Set(settings.map { "\($0.domain)\u{0}\($0.key)\u{0}\($0.thisHost)" })
        guard names.count == settings.count else {
            return nil
        }
        return LocaleProbeReport(
            identifier: escaped(report.identifier), sample: escaped(report.sample), runnerSettings: settings.sorted()
        )
    }

    /// `value` escaped, its first 256 scalars only, with `…` when it was longer.
    private static func bounded(_ value: String) -> String {
        let scalars = value.unicodeScalars
        guard scalars.count > 256 else {
            return escaped(value)
        }
        var kept = String.UnicodeScalarView()
        kept.append(contentsOf: scalars.prefix(256))
        return escaped(String(kept)) + "…"
    }

    /// NFR-14's spirit for a value the probe supplies: every scalar outside printable ASCII, and `"`
    /// and `\`, becomes `\u{XXXX}` (uppercase hex, at least four digits).
    static func escaped(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            if (0x20...0x7E).contains(scalar.value), scalar != "\"", scalar != "\\" {
                result.unicodeScalars.append(scalar)
            } else {
                let hex = String(scalar.value, radix: 16, uppercase: true)
                result += "\\u{" + String(repeating: "0", count: max(0, 4 - hex.count)) + hex + "}"
            }
        }
        return result
    }
}
