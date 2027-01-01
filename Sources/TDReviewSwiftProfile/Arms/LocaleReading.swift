/// EX-10, §12.6 (E102): the run's one locale reading, as the fingerprint's `locale` value gives it.
enum LocaleReading: Hashable, Sendable {
    /// What the probe wrote, validated and escaped (``LocaleProbe/validated(_:)``).
    case read(LocaleProbeReport)
    /// No probe command (in-process callers): nothing was spawned.
    case notConfigured
    /// The probe failed for the reason given.
    case failed(String)

    /// E102: the fingerprint's `locale` value, always ending with the pinned `LC_ALL`.
    var fingerprintValue: String {
        let pin = "; LC_ALL=" + (SwiftDeterminismControls.pinned["LC_ALL"] ?? "")
        switch self {
        case .read(let report):
            let settings = report.runnerSettings.map { setting in
                let channel = LocaleProbe.runnerDomains.first { $0.domain == setting.domain }?.channel ?? setting.domain
                return "; \(channel)'s runner (\(setting.domain)) sets \(setting.key)=\(setting.value)"
                    + (setting.thisHost ? " (this host)" : "")
            }
            return "Locale.current=\(report.identifier); 1234.5 formats as \"\(report.sample)\""
                + settings.joined() + pin

        case .notConfigured:
            return "Locale.current not read (no probe command)" + pin

        case .failed(let reason):
            return "Locale.current not read (\(reason))" + pin
        }
    }

    /// E102: the report's warning when the probe failed; `nil` otherwise.
    var warning: String? {
        guard case .failed(let reason) = self else {
            return nil
        }
        return "the locale probe failed (\(reason)), so the fingerprint's locale gives only LC_ALL, which "
            + "Foundation's Locale.current does not follow on macOS (EX-10, E102)"
    }
}
