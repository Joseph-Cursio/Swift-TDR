/// Why a row is Support-affected (CL-2). NZ-1 clusters findings by support file.
public struct SupportCause: Hashable, Sendable, Codable, Comparable {
    public enum Kind: String, CaseIterable, Hashable, Sendable, Codable {
        /// Non-test code in a test-target file changed, or the test now reaches other code there than it did (D9).
        case helper
        /// A test-target file swapped one import for another, so its code may call another module's (E146).
        case imports
        /// A non-Swift file under the test target changed (D10).
        case resource
        /// `Package.swift` changed (D11).
        case manifest
        /// This test's own non-silencing traits changed (D7).
        case trait
    }

    public var kind: Kind
    /// The file responsible; for `trait`, the test's own file.
    public var path: String

    public init(kind: Kind, path: String) {
        self.kind = kind
        self.path = path
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.kind.rawValue, lhs.path) < (rhs.kind.rawValue, rhs.path)
    }
}
