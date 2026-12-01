import Foundation

/// The xUnit file did not parse: the run's XCTest tests get no outcomes from it (NO-1).
public struct XUnitFormatError: Error, Equatable, LocalizedError {
    public var errorDescription: String? { "the xUnit file is not well-formed XML" }
}
