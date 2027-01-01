@testable import TDReviewCore
import Testing

/// One rendered report variant for the FI-9 test: its rows, its context, and lines its text must
/// hold, so the variant is known to reach the template it is there for.
struct ReportVariant: Sendable, CustomTestStringConvertible {
    var name: String
    var rows: [MatrixRow]
    var context: FindingsContext
    var markers: [String]

    var testDescription: String { name }
}
