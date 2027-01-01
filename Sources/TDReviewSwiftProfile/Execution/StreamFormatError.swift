import Foundation
import TDReviewCore

/// The event stream could not be read: the run's tests get no outcomes from it. After another version, those of the
/// targets it names read INFRA (NO-1, E124); after a malformed record, which a process killed while it wrote can leave,
/// they are rerun (E101).
public enum StreamFormatError: Error, Equatable, LocalizedError {
    /// The requested version is not one TD-Review reads (SW-2).
    case unsupportedVersion(String)
    /// Every record was written by another stream version than the one requested; `line` is the first.
    case versionMismatch(expected: String, found: UnreadRecords, line: Int)
    /// A line that is not a stream record, before the last line.
    case malformedRecord(line: Int)

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            "event stream version \(version) is not read (supported: "
                + SwiftTestingStreamVersion.supported.sorted().joined(separator: ", ") + ")"

        case let .versionMismatch(expected, found, line):
            "event stream line \(line) has version \(found.versions.joined(separator: ", ")), expected \(expected)"

        case .malformedRecord(let line):
            "event stream line \(line) is not a stream record"
        }
    }
}
