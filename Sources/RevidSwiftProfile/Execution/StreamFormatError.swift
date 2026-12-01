import Foundation

/// The event stream could not be read: the run's tests get no outcomes from it, and the
/// caller reports the run as INFRA (NO-1).
public enum StreamFormatError: Error, Equatable, LocalizedError {
    /// The requested version is not one revid reads (SW-2).
    case unsupportedVersion(String)
    /// A record was written by another stream version than the one requested.
    case versionMismatch(expected: String, found: String, line: Int)
    /// A line that is not a stream record, before the last line.
    case malformedRecord(line: Int)

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            "event stream version \(version) is not read (supported: "
                + SwiftTestingStreamVersion.supported.sorted().joined(separator: ", ") + ")"

        case let .versionMismatch(expected, found, line):
            "event stream line \(line) has version \(found), expected \(expected)"

        case .malformedRecord(let line):
            "event stream line \(line) is not a stream record"
        }
    }
}
