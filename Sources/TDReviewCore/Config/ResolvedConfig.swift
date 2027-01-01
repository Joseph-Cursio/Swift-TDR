/// CF-3 (E58): the values a run uses, each from the command line, the configuration file or the
/// profile's default, in that precedence, with where each came from.
public struct ResolvedConfig: Hashable, Sendable {
    /// The values the command line gave; `nil` where it gave none.
    public struct CommandLine: Hashable, Sendable {
        public var tier: Int?
        public var repetitions: Int?
        public var watchdog: Double?

        public init(tier: Int? = nil, repetitions: Int? = nil, watchdog: Double? = nil) {
            self.tier = tier
            self.repetitions = repetitions
            self.watchdog = watchdog
        }
    }

    /// The profile's defaults (SW-20's 120 s watchdog, EX-5's k = 3, tier 2).
    public struct Defaults: Hashable, Sendable {
        public var tier: Int
        public var repetitions: Int
        public var watchdog: Double

        public init(tier: Int = 2, repetitions: Int = 3, watchdog: Double = 120) {
            self.tier = tier
            self.repetitions = repetitions
            self.watchdog = watchdog
        }
    }

    public var tier: Int
    public var repetitions: Int
    public var watchdog: Double
    public var declarations: ClassificationDeclarations
    public var knownFlaky: [String]
    public var pinned: [String: String]
    /// The file the values came from (`.td-review.yml at base 3f1c2ab`), or why there is none.
    public var file: ConfigFile
    /// Every key with its value and source, in key order (`td-review config --explain`, RP-1).
    public var entries: [ConfigEntry]

    /// CF-3: the command line over `config` over `defaults`.
    public init(commandLine: CommandLine, config: TDReviewConfig, file: ConfigFile, defaults: Defaults = Defaults()) {
        let fileSource = file.entrySource
        func pick<Value>(_ cli: Value?, flag: String, _ configured: Value?, _ fallback: Value) -> (Value, String) {
            if let cli {
                return (cli, "command line (\(flag))")
            }
            if let configured {
                return (configured, fileSource)
            }
            return (fallback, ConfigEntry.profileDefault)
        }
        let tierPick = pick(commandLine.tier, flag: "--tier", config.tier, defaults.tier)
        let repeatPick = pick(commandLine.repetitions, flag: "--repeat", config.repetitions, defaults.repetitions)
        let watchdogPick = pick(commandLine.watchdog, flag: "--watchdog", config.watchdog, defaults.watchdog)
        tier = tierPick.0
        repetitions = repeatPick.0
        watchdog = watchdogPick.0
        declarations = config.declarations
        knownFlaky = config.knownFlaky
        pinned = config.pinned
        self.file = file

        let listSource = { (values: [String]) in values.isEmpty ? ConfigEntry.profileDefault : fileSource }
        let globs = config.snapshots.map(\.text)
        let pins = config.pinned.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
        entries = [
            ConfigEntry(key: "known_flaky", values: config.knownFlaky, source: listSource(config.knownFlaky)),
            ConfigEntry(key: "pinned", values: pins, source: listSource(pins)),
            ConfigEntry(key: "repeat", values: [String(repeatPick.0)], source: repeatPick.1),
            ConfigEntry(key: "snapshots", values: globs, source: listSource(globs)),
            ConfigEntry(key: "test_support", values: config.testSupport, source: listSource(config.testSupport)),
            ConfigEntry(key: "tier", values: [String(tierPick.0)], source: tierPick.1),
            ConfigEntry(key: "watchdog", values: [Self.seconds(watchdogPick.0)], source: watchdogPick.1),
        ]
    }

    /// `120`, or `90.5`: seconds as the file would write them.
    static func seconds(_ value: Double) -> String {
        value.rounded() == value && abs(value) < 1e15 ? String(Int(value)) : String(value)
    }

    /// `td-review classify`'s header line (IN-6 "profile + CF-1"): the file and the two keys the
    /// classification reads.
    public var declarationLine: String {
        let list = { (values: [String]) in values.isEmpty ? "none" : values.joined(separator: ", ") }
        let support = list(declarations.testSupport)
        let snapshots = list(declarations.snapshots.map(\.text))
        return "config (CF-1, CF-3): \(file.label); test_support: \(support); snapshots: \(snapshots)"
    }

    /// What the report's header shows (RP-1, CF-3).
    public var report: ConfigReport {
        ConfigReport(file: file.label, entries: entries)
    }
}
