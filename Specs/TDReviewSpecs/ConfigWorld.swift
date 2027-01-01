import Gherkin
import TDReviewCore
import TDReviewSwiftProfile

/// A `.td-review.yml`, in whichever commits the scenario puts it, and a command line, and what they resolve to
/// (CF-1, CF-3, E57).
struct ConfigWorld {
    /// What the steps put on the command line.
    struct Options: Equatable {
        /// The commit `--base` names.
        var base: String?
        /// The file `--config` names.
        var file: String?
        var values = ResolvedConfig.CommandLine()
    }

    /// What reading the file gave: the values, or why TD-Review cannot use it.
    private var outcome: Result<ResolvedConfig, ConfigError>?
    private var warnings: [String] = []
    private var files = ConfigFiles()
    /// The commit `--base` names.
    private var baseOption: String?
    /// The file `--config` names.
    private var configOption: String?
    private var commandLine = ResolvedConfig.CommandLine()

    /// `Given the .td-review.yml:` (its text) or `Given no .td-review.yml` (nil): the base commit's.
    mutating func setFile(_ text: String?) throws {
        try expect(files.base == nil, "The scenario says twice what the .td-review.yml is.")
        files.base = text.map(ConfigFiles.Copy.text) ?? .absent
    }

    /// `And the .td-review.yml at head:` or `And no .td-review.yml at head` (nil).
    mutating func setHeadFile(_ text: String?) throws {
        try expect(files.head == nil, "The scenario says twice what the .td-review.yml at head is.")
        files.head = text.map(ConfigFiles.Copy.text) ?? .absent
    }

    /// `And a .revid.yml, as the file was called before:`
    mutating func setFormerFile(_ text: String) throws {
        try expect(files.former == nil, "The scenario says twice what the .revid.yml is.")
        files.former = text
    }

    /// `And main has since changed the .td-review.yml to:`, in a commit the pull request's branch doesn't have.
    mutating func setMainFile(_ text: String) throws {
        try expect(files.main == nil, "The scenario says twice what main changed the .td-review.yml to.")
        files.main = .text(text)
    }

    /// `And an uncommitted ci.yml:`, in the checkout's package directory.
    mutating func addUncommitted(_ name: String, _ text: String) throws {
        try expect(!name.contains("/"), "\"\(name)\" is no file name: the file is in the package directory.")
        try expect(files.uncommitted[name] == nil, "The scenario says twice what the uncommitted \(name) is.")
        files.uncommitted[name] = text
    }

    /// `And the package is in Packages/Ledger, and the repository root has its own .td-review.yml:`.
    mutating func setPackage(_ directory: String, rootFile text: String) throws {
        try expect(files.package.isEmpty, "The scenario says twice where the package is.")
        files.package = ChangedPathDiff.normalisedPrefix(directory)
        try expect(!files.package.isEmpty, "\"\(directory)\" is the repository root, not a directory below it.")
        files.atRoot = text
    }

    /// `And the command line has --tier 0`. A value `td-review pr` refuses fails, as no run would have it.
    mutating func addOption(_ option: String, _ value: String) throws {
        let number = Double(value)
        let whole = Int(value)
        switch option {
        case "--tier" where whole.flatMap(Tier.init(rawValue:)) != nil: commandLine.tier = whole
        case "--repeat" where (whole ?? 0) >= 1: commandLine.repetitions = whole
        case "--watchdog" where (number ?? 0) > 0: commandLine.watchdog = number
        case "--base" where value == "main": baseOption = value
        case "--config": configOption = value

        default:
            throw StepFailure(
                "\"\(option) \(value)\" is none of --tier (0 to 2), --repeat (1 or more), "
                    + "--watchdog (above 0), --base (main) and --config (a file)."
            )
        }
    }

    /// `When the configuration is read`: as every TD-Review command does it once it knows the head (find the base
    /// commit, load its file or `--config`'s, refuse reserved variables, then resolve against the command line and
    /// the defaults).
    mutating func read() throws {
        try expect(files.base != nil, "The scenario doesn't say what the .td-review.yml is.")
        do {
            let loaded = try ConfigRepository.load(files, base: baseOption, config: configOption)
            try SwiftDeterminismControls.checkConfigured(loaded.config, origin: loaded.file.label)
            outcome = .success(ResolvedConfig(commandLine: commandLine, config: loaded.config, file: loaded.file))
            warnings = loaded.warnings + KnownFlakyChangeRenderer.warnings(loaded.knownFlakyChange)
        } catch let error as ConfigError {
            outcome = .failure(error)
        }
    }

    /// `When the run is judged`: the tests the file lists as known flaky (CF-2), none when the scenario has no
    /// file. Judging reads no other setting, so one the scenario gives fails instead of being ignored.
    mutating func readKnownFlaky() throws -> [String] {
        let hasOption = baseOption != nil || configOption != nil || commandLine != ResolvedConfig.CommandLine()
        guard files != ConfigFiles() || hasOption else {
            return []
        }
        try read()
        let others = try requireSettings().filter { $0.source != "profile default" && $0.key != "known_flaky" }
        try expect(
            others.isEmpty,
            "Judging a run reads only known_flaky, and the scenario sets \(others.map(\.key).joined(separator: ", "))."
        )
        return try requireConfig().knownFlaky
    }

    /// `When the pull request is judged`: the options the scenario gives. Its files are the pull request's, so a
    /// `.td-review.yml` given by the steps of config/ would be ignored, and fails instead.
    func requireOptionsAlone() throws -> Options {
        try expect(
            files == ConfigFiles(),
            "Give the .td-review.yml as a file of the pull request: \".td-review.yml at base is:\"."
        )
        return Options(base: baseOption, file: configOption, values: commandLine)
    }

    /// Every setting with its value and source, as `td-review config --explain` lists them. The values a run uses are
    /// kept apart from that list, so one that differs fails.
    func requireSettings() throws -> [ConfigEntry] {
        let config = try requireConfig()
        let used = Self.usedValues(config)
        for entry in config.entries {
            try expect(
                used[entry.key] == entry.values,
                "TD-Review lists \(entry.values) for \(entry.key), and a run would use \(used[entry.key] ?? [])."
            )
        }
        return config.entries
    }

    /// Where the report's header says the configuration came from (RP-1).
    func requireSource() throws -> String {
        try requireConfig().report.file
    }

    /// What TD-Review warns of on reading the file.
    func requireWarnings() throws -> [String] {
        _ = try requireConfig()
        return warnings
    }

    /// The values `td-review pr` and `td-review classify` read, by the setting's name.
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
        case .success: throw StepFailure("TD-Review accepts the file.")
        case .failure(let error): return error
        }
    }

    private func requireConfig() throws -> ResolvedConfig {
        switch try requireOutcome() {
        case .success(let config): return config
        case .failure(let error): throw StepFailure("TD-Review refuses the file: \(error)")
        }
    }

    private func requireOutcome() throws -> Result<ResolvedConfig, ConfigError> {
        guard let outcome else {
            throw StepFailure("The configuration wasn't read yet: a When step comes before this.")
        }
        return outcome
    }
}
