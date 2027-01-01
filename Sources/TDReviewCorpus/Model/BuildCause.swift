/// §16 M0's buildability causes, one per side, assigned by ``BuildCauseClassifier``.
public enum BuildCause: String, CaseIterable, Codable, Hashable, Sendable {
    /// A compiler error with a source location, or a tools-version or PackageDescription error.
    case compilerOrLanguage = "compiler-or-language"
    /// SwiftPM could not resolve or fetch a dependency.
    case dependencyResolution = "dependency-resolution"
    /// EX-10's cutoff could not be met, or, with no `Package.resolved`, was not applied because SwiftPM
    /// refused the cutoff pins (TD-Review's own disclosures). E81: the run may still build, and M0 counts the
    /// case as a cause; a side that built also counts a cutoff not applied because the first, unbounded
    /// resolve failed. A side that did not build reads its build's more specific cause instead, and
    /// never this one for a failed first resolve (no pin was read).
    case cutoffFailed = "cutoff-failed"
    /// A module or SDK the macOS build does not have (`UIKit`, `Glibc`, ...), or a platform version
    /// requirement.
    case platform
    /// Anything else: a stopped build, a link error, an unlocated error.
    case other
}
