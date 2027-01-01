/// EX-10, E102: an AppleLanguages or AppleLocale value a test runner's own preferences domain sets, as
/// the locale probe read it.
struct LocaleRunnerSetting: Codable, Hashable, Sendable, Comparable {
    /// The runner's preferences domain (``LocaleProbe/runnerDomains``).
    var domain: String
    /// One of ``LocaleProbe/keys``.
    var key: String
    /// Set for this host only (`kCFPreferencesCurrentHost`), not for any host.
    var thisHost: Bool
    var value: String

    /// NFR-1: ordered by domain, key, any host before this host, then value, so the order is total.
    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.domain != rhs.domain { return lhs.domain < rhs.domain }
        if lhs.key != rhs.key { return lhs.key < rhs.key }
        if lhs.thisHost != rhs.thisHost { return !lhs.thisHost }
        return lhs.value < rhs.value
    }
}
