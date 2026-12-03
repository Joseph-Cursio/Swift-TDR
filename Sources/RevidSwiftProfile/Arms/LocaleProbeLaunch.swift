/// EX-10, E102: how `revid pr` starts the locale probe (``LocaleProbe``).
public enum LocaleProbeLaunch: Hashable, Sendable {
    /// In-process callers (tests): nothing is spawned, and the fingerprint says the locale was not read.
    case notConfigured
    /// The probe's command; the path of the file it writes is appended.
    case command([String])
    /// `revid pr` could not find its own executable.
    case executableNotFound
}
