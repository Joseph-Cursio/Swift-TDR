import Foundation
@testable import RevidCore
@testable import RevidSwiftProfile
import Testing

/// EX-10, §12.6 (E102): the fingerprint's locale is what one probe process, started in the tests'
/// environment, reads; the parent validates and escapes it. Fake probes are `/bin/sh` scripts, whose
/// `$0` is the output path the parent appends.
@Suite("The fingerprint's locale probe (EX-10, E102)")
struct LocaleProbeTests {
    static let identifier = "en_US@rg=gbzzzz;fw=mon;mu=celsius;hours=h23"

    /// The probe's JSON with a narrow no-break space in the sample, both runner domains' settings, a
    /// foreign domain and an unknown key, unsorted.
    static let json = """
        {"identifier":"\(identifier)","runnerSettings":[\
        {"domain":"swiftpm-testing-helper","key":"AppleLocale","thisHost":true,"value":"de_DE"},\
        {"domain":"com.example.other","key":"AppleLocale","thisHost":false,"value":"fr_FR"},\
        {"domain":"com.apple.dt.xctest.tool","key":"AppleMetricUnits","thisHost":false,"value":"1"},\
        {"domain":"com.apple.dt.xctest.tool","key":"AppleLanguages","thisHost":false,"value":"(en-GB, fr)"}\
        ],"sample":"1\u{202F}234,5"}
        """

    static func writing(_ text: String, then tail: String = "") -> LocaleProbeLaunch {
        script("printf '%s' '\(text)' > \"$0\"" + tail)
    }

    static func script(_ text: String) -> LocaleProbeLaunch {
        .command(["/bin/sh", "-c", text])
    }

    static func temporaryDirectory() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("revid-e102-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }

    /// Runs `launch` in a fresh directory, removed afterwards.
    static func reading(
        _ launch: LocaleProbeLaunch, configured: [String: String] = [:], timeout: Double = LocaleProbe.timeout
    ) throws -> LocaleReading {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        return LocaleProbe.run(
            launch, directory: FilePath.join(root, "locale-probe"), configured: configured, timeout: timeout
        )
    }

    static let expected = #"Locale.current=en_US@rg=gbzzzz;fw=mon;mu=celsius;hours=h23; 1234.5 formats as "#
        + #""1\u{202F}234,5"; XCTest's runner (com.apple.dt.xctest.tool) sets AppleLanguages=(en-GB, fr); "#
        + #"Swift Testing's runner (swiftpm-testing-helper) sets AppleLocale=de_DE (this host); LC_ALL=en_US_POSIX"#

    /// Every reason `LocaleProbe.run` can give, as it spells them (the timeout at its default 10 s).
    static let failureReasons = [
        "the probe could not be started",
        "the probe showed no progress for 10 s and was stopped",
        "the probe exited with status 3",
        "the probe was stopped by signal 9",
        "the probe's output could not be read",
        "revid's own executable could not be found",
    ]

    @Test("A default formatter's sample follows its locale")
    func sample() {
        let german = NumberFormatter()
        german.locale = Locale(identifier: "de_DE")
        #expect(LocaleProbe.sample(german) == "1.234,5")
        let american = NumberFormatter()
        american.locale = Locale(identifier: "en_US")
        #expect(LocaleProbe.sample(american) == "1,234.5")
    }

    @Test("Everything outside printable ASCII, and the quote and backslash, is escaped")
    func escaping() {
        let text = "a\u{202F}b\"c\\d\te\u{1F600}"
        #expect(LocaleProbe.escaped(text) == #"a\u{202F}b\u{0022}c\u{005C}d\u{0009}e\u{1F600}"#)
        #expect(LocaleProbe.escaped("en_US 1,234.5") == "en_US 1,234.5")
    }

    @Test("A probe's reading keeps the identifier, escapes the sample and keeps only the runners' locale keys")
    func normalReading() throws {
        let reading = try Self.reading(Self.writing(Self.json))
        guard case .read(let report) = reading else {
            Issue.record("expected a reading, got \(reading)")
            return
        }
        #expect(report.identifier == Self.identifier)
        #expect(report.sample == #"1\u{202F}234,5"#)
        #expect(report.runnerSettings == [
            LocaleRunnerSetting(
                domain: "com.apple.dt.xctest.tool", key: "AppleLanguages", thisHost: false, value: "(en-GB, fr)"
            ),
            LocaleRunnerSetting(domain: "swiftpm-testing-helper", key: "AppleLocale", thisHost: true, value: "de_DE"),
        ])
        #expect(reading.fingerprintValue == Self.expected)
        #expect(reading.warning == nil)
    }

    @Test("A long setting value is cut to 256 scalars")
    func longValue() {
        let long = String(repeating: "x", count: 300)
        let report = LocaleProbeReport(identifier: "en_US", sample: "1", runnerSettings: [
            LocaleRunnerSetting(domain: "swiftpm-testing-helper", key: "AppleLocale", thisHost: false, value: long),
        ])
        let value = LocaleProbe.validated(report)?.runnerSettings.first?.value
        #expect(value == String(repeating: "x", count: 256) + "…")
    }

    @Test("A setting the probe wrote twice makes its output unreadable, in either order (NFR-1)")
    func duplicateSetting() {
        func setting(_ value: String, thisHost: Bool = false) -> LocaleRunnerSetting {
            LocaleRunnerSetting(domain: "swiftpm-testing-helper", key: "AppleLocale", thisHost: thisHost, value: value)
        }
        func report(_ settings: [LocaleRunnerSetting]) -> LocaleProbeReport {
            LocaleProbeReport(identifier: "en_US", sample: "1", runnerSettings: settings)
        }
        let twice = [
            [setting("a"), setting("b")], [setting("b"), setting("a")], Array(repeating: setting("a"), count: 10_000),
        ]
        for settings in twice {
            #expect(LocaleProbe.validated(report(settings)) == nil)
        }
        let distinct = report([setting("a", thisHost: true), setting("a")])
        #expect(LocaleProbe.validated(distinct)?.runnerSettings == [setting("a"), setting("a", thisHost: true)])
    }

    @Test("A probe file longer than 64 KiB is not read")
    func oversizedFile() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let path = FilePath.join(root, "locale.json")
        let padding = String(repeating: " ", count: LocaleProbe.maximumFileSize)
        try Data((Self.json + padding).utf8).write(to: URL(fileURLWithPath: path))
        #expect(LocaleProbe.contents(path) == nil)
        try Data(Self.json.utf8).write(to: URL(fileURLWithPath: path))
        #expect(LocaleProbe.contents(path) == Data(Self.json.utf8))
        let padded = try Self.reading(Self.writing(Self.json, then: "; head -c 70000 /dev/zero >> \"$0\""))
        #expect(padded == .failed(LocaleProbe.unreadable))
    }

    @Test("#23: the probe runs in the tests' environment, with a home and temporary directory that exist")
    func environment() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let directory = FilePath.join(root, "locale-probe")
        let probe = Self.script("env > \"$0.env\"; printf '%s' '\(Self.json)' > \"$0\"")
        let reading = LocaleProbe.run(probe, directory: directory, configured: ["FEATURE": "on"])
        #expect(reading.fingerprintValue == Self.expected)
        let dump = try String(contentsOfFile: FilePath.join(directory, "locale.json.env"), encoding: .utf8)
        var environment: [String: String] = [:]
        for line in dump.split(separator: "\n") {
            guard let equals = line.firstIndex(of: "=") else {
                continue
            }
            environment[String(line[..<equals])] = String(line[line.index(after: equals)...])
        }
        let home = FilePath.join(directory, "home")
        #expect(environment["HOME"] == home)
        #expect(environment["CFFIXED_USER_HOME"] == home)
        #expect(environment["TMPDIR"] == FilePath.join(directory, "tmp") + "/")
        #expect(FileManager.default.fileExists(atPath: home))
        #expect(FileManager.default.fileExists(atPath: FilePath.join(directory, "tmp")))
        #expect(environment["TZ"] == "UTC")
        #expect(environment["LC_ALL"] == "en_US_POSIX")
        #expect(environment["FEATURE"] == "on")
        let allowed = Set(SwiftDeterminismControls.passedThrough + Array(SwiftDeterminismControls.pinned.keys)
            + ["HOME", "CFFIXED_USER_HOME", "TMPDIR", "FEATURE", "PWD", "SHLVL", "OLDPWD", "_"])
        let unexpected = environment.keys.filter { !allowed.contains($0) }.sorted()
        #expect(unexpected.isEmpty, "\(unexpected)")
    }

    @Test("A probe that fails gives its reason")
    func failures() throws {
        CleanupRegistry.shared.installSignalHandlers()
        let unreadable = "the probe's output could not be read"
        let long = String(repeating: "1", count: 65)
        let cases: [(LocaleProbeLaunch, String)] = [
            (Self.script("exit 3"), "the probe exited with status 3"),
            // SIGTERM reaches the probe even after a pipeline in this process installed `CleanupRegistry`'s
            // handlers, which ignore it in revid (E103).
            (Self.script("kill -TERM $$"), "the probe was stopped by signal 15"),
            (Self.script("true"), unreadable),
            (Self.writing("not json"), unreadable),
            (Self.writing(#"{"identifier":"","runnerSettings":[],"sample":"1"}"#), unreadable),
            (Self.writing(#"{"identifier":"en_US","runnerSettings":[],"sample":"\#(long)"}"#), unreadable),
            (.command(["/nonexistent/revid", LocaleProbe.subcommand]), "the probe could not be started"),
            (.executableNotFound, "revid's own executable could not be found"),
        ]
        for (launch, reason) in cases {
            let reading = try Self.reading(launch)
            #expect(reading == .failed(reason), "\(launch)")
        }
    }

    @Test("A probe that shows no progress is stopped; one that wrote its file first still reads")
    func timeout() throws {
        let stopped = try Self.reading(Self.script("sleep 5; true"), timeout: 0.5)
        #expect(stopped == .failed("the probe showed no progress for 0.5 s and was stopped"))
        let late = try Self.reading(Self.writing(Self.json, then: "; sleep 5; true"), timeout: 0.5)
        #expect(late.fingerprintValue == Self.expected)
    }

    @Test("No probe command spawns nothing and creates no directory")
    func notConfigured() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let directory = FilePath.join(root, "locale-probe")
        #expect(LocaleProbe.run(.notConfigured, directory: directory, configured: [:]) == .notConfigured)
        #expect(!FileManager.default.fileExists(atPath: directory))
    }

    @Test("The fingerprint's locale value and the warning, exactly, with no deny-listed wording (FI-9)")
    func exactStrings() throws {
        let report = LocaleProbeReport(identifier: "en_US", sample: "1,234.5", runnerSettings: [])
        let reason = "the probe exited with status 3"
        let cases: [(LocaleReading, String)] = [
            (.read(report), #"Locale.current=en_US; 1234.5 formats as "1,234.5"; LC_ALL=en_US_POSIX"#),
            (.notConfigured, "Locale.current not read (no probe command); LC_ALL=en_US_POSIX"),
            (.failed(reason), "Locale.current not read (the probe exited with status 3); LC_ALL=en_US_POSIX"),
        ]
        for (reading, value) in cases {
            let fingerprint = SwiftToolchain.fingerprint(versionLine: "Swift 6.4", channels: [], locale: reading)
            #expect(fingerprint["locale"] == value)
        }
        #expect(LocaleReading.read(report).warning == nil)
        #expect(LocaleReading.notConfigured.warning == nil)
        let warning = try #require(LocaleReading.failed(reason).warning)
        #expect(warning == "the locale probe failed (the probe exited with status 3), so the fingerprint's locale "
            + "gives only LC_ALL, which Foundation's Locale.current does not follow on macOS (EX-10, E102)")
        let mayMask = try #require(SwiftDeterminismControls.controls.first { $0.name == "time zone and locale" })
            .mayMask
        var texts = cases.map(\.1) + [Self.expected, warning, mayMask]
        for failure in Self.failureReasons {
            let failed = LocaleReading.failed(failure)
            #expect(failed.fingerprintValue == "Locale.current not read (\(failure)); LC_ALL=en_US_POSIX")
            texts.append(failed.fingerprintValue)
            texts.append(try #require(failed.warning))
        }
        for text in texts {
            #expect(DenyList.violations(in: text).isEmpty, "\(text)")
        }
    }

    #if os(macOS)
    @Test("The probe process's side writes Locale.current, the same bytes twice (NFR-1)")
    func writes() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        let first = FilePath.join(root, "first.json")
        let second = FilePath.join(root, "second.json")
        try LocaleProbe.write(to: first)
        try LocaleProbe.write(to: second)
        let data = try Data(contentsOf: URL(fileURLWithPath: first))
        let report = try JSONDecoder().decode(LocaleProbeReport.self, from: data)
        #expect(report.identifier == Locale.current.identifier)
        #expect(!report.sample.isEmpty)
        #expect(try Data(contentsOf: URL(fileURLWithPath: second)) == data)
    }
    #endif
}
