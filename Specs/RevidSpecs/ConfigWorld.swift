import Gherkin
import RevidCore
import RevidSwiftProfile

/// A configuration file and a command line, and what they resolve to (CF-1, CF-3).
struct ConfigWorld {
    /// The base commit the file is read from; the report shortens it to `3f1c2ab`.
    private static let base = "3f1c2ab4d5e6f708192a3b4c5d6e7f8091a2b3c4"

    /// What reading the file gave: the values, or why revid cannot use it.
    private var outcome: Result<ResolvedConfig, ConfigError>?
    private var text: String?
    private var isSaid = false
    private var commandLine = ResolvedConfig.CommandLine()

    /// `Given the .revid.yml:` (its text) or `Given no .revid.yml` (nil).
    mutating func setFile(_ text: String?) throws {
        try expect(!isSaid, "The scenario says twice what the .revid.yml is.")
        self.text = text
        isSaid = true
    }

    /// `And the command line has --tier 0`. A value `revid pr` refuses fails, as no run would have it.
    mutating func addOption(_ option: String, _ value: String) throws {
        let number = Double(value)
        let whole = Int(value)
        switch option {
        case "--tier" where whole.flatMap(Tier.init(rawValue:)) != nil: commandLine.tier = whole
        case "--repeat" where (whole ?? 0) >= 1: commandLine.repetitions = whole
        case "--watchdog" where (number ?? 0) > 0: commandLine.watchdog = number

        default:
            throw StepFailure(
                "\"\(option) \(value)\" is none of --tier (0 to 2), --repeat (1 or more) and --watchdog (above 0)."
            )
        }
    }

    /// `When the configuration is read`: as every revid command does it once it has the base commit's file
    /// (parse, refuse reserved variables, then resolve against the command line and the defaults).
    mutating func read() throws {
        try expect(isSaid, "The scenario doesn't say what the .revid.yml is.")
        let path = ConfigLoader.fileName
        let file = text == nil ? ConfigFile.none(path: path, commit: Self.base) : .base(path: path, commit: Self.base)
        do {
            let config = try text.map { try RevidConfig.parse($0, origin: file.label) } ?? RevidConfig()
            try SwiftDeterminismControls.checkConfigured(config, origin: file.label)
            outcome = .success(ResolvedConfig(commandLine: commandLine, config: config, file: file))
        } catch let error as ConfigError {
            outcome = .failure(error)
        }
    }

    /// `When the run is judged`: the tests the file lists as known flaky (CF-2), none when the scenario has no
    /// file. Judging reads no other setting, so one the scenario gives fails instead of being ignored.
    mutating func readKnownFlaky() throws -> [String] {
        guard isSaid || commandLine != ResolvedConfig.CommandLine() else {
            return []
        }
        try read()
        let others = try requireSettings().filter { $0.source != "profile default" && $0.key != "known_flaky" }
        try expect(
            others.isEmpty,
            "Judging a run reads only known_flaky, and the scenario sets \(others.map(\.key).joined(separator: ", "))."
        )
        return try requireOutcome().get().knownFlaky
    }

    /// Every setting with its value and source, as `revid config --explain` lists them. The values a run uses are
    /// kept apart from that list, so one that differs fails.
    func requireSettings() throws -> [ConfigEntry] {
        switch try requireOutcome() {
        case .success(let config):
            let used = Self.usedValues(config)
            for entry in config.entries {
                try expect(
                    used[entry.key] == entry.values,
                    "revid lists \(entry.values) for \(entry.key), and a run would use \(used[entry.key] ?? [])."
                )
            }
            return config.entries

        case .failure(let error): throw StepFailure("revid refuses the file: \(error)")
        }
    }

    /// The values `revid pr` and `revid classify` read, by the setting's name.
    private static func usedValues(_ config: ResolvedConfig) -> [String: [String]] {
        let seconds = config.watchdog
        return [
            "known_flaky": config.knownFlaky,
            "pinned": config.pinned.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" },
            "repeat": [String(config.repetitions)],
            "snapshots": config.declarations.snapshots.map(\.text),
            "test_support": config.declarations.testSupport,
            "tier": [String(config.tier)],
            "watchdog": [seconds.rounded() == seconds ? String(Int(seconds)) : String(seconds)],
        ]
    }

    func requireError() throws -> ConfigError {
        switch try requireOutcome() {
        case .success: throw StepFailure("revid accepts the file.")
        case .failure(let error): return error
        }
    }

    private func requireOutcome() throws -> Result<ResolvedConfig, ConfigError> {
        guard let outcome else {
            throw StepFailure("The configuration wasn't read yet: a When step comes before this.")
        }
        return outcome
    }
}
