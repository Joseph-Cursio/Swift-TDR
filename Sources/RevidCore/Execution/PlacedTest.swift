/// A test as a run or the inventory places it: its key without ID-3's tie-breaker, and the file and line that
/// tell it from the others with that key (E119).
public struct PlacedTest: Hashable, Sendable, Codable, Comparable {
    public var key: TestKey
    /// `nil` when the runner names none (XCTest).
    public var file: String?
    public var line: Int?

    public init(key: TestKey, file: String? = nil, line: Int? = nil) {
        self.key = key
        self.file = file
        self.line = line
    }

    /// Whether `declaration` can be this test: the same name, and the same file and lines where both give them.
    public func isDeclared(by declaration: TestDeclaration) -> Bool {
        guard key.withoutTieBreaker == declaration.key.withoutTieBreaker else {
            return false
        }
        if let file, let declared = declaration.key.tieBreakerFile, file != declared {
            return false
        }
        guard declaration.twins > 1, let line, let span = declaration.span else {
            return true
        }
        return (span.start...span.end).contains(line)
    }

    /// By key, then file, then line (NFR-1).
    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.key, lhs.file ?? "", lhs.line ?? 0) < (rhs.key, rhs.file ?? "", rhs.line ?? 0)
    }
}
