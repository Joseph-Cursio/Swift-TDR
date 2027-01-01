/// EX-10, E102: the file the locale probe writes (JSON, sorted keys, settings sorted, NFR-1).
struct LocaleProbeReport: Codable, Hashable, Sendable {
    /// `Locale.current.identifier` in the probe process.
    var identifier: String
    /// 1234.5 from a default decimal `NumberFormatter` (``LocaleProbe/sample(_:)``).
    var sample: String
    /// What the test runners' own preferences domains set (``LocaleProbe/runnerSettings()``).
    var runnerSettings: [LocaleRunnerSetting]
}
