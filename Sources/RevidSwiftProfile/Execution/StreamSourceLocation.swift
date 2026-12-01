/// A record's `sourceLocation`. Only stable fields are decoded: `_filePath` (6.3) is unstable
/// and never read (SW-2).
struct StreamSourceLocation: Decodable, Hashable, Sendable {
    var fileID: String?
    var filePath: String?
    var line: Int?
    var column: Int?
}
