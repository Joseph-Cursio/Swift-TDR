/// A function in a test context that the runner would not discover (D6).
public struct UndiscoveredFunction: Hashable, Sendable, Codable {
    /// Built like a test key: module, suite path, and name (Swift Testing form with labels,
    /// bare name for XCTest methods).
    public var key: TestKey
    public var file: String
    public var bodyHash: String
    public var isEmptyBody: Bool

    public init(key: TestKey, file: String, bodyHash: String, isEmptyBody: Bool) {
        self.key = key
        self.file = file
        self.bodyHash = bodyHash
        self.isEmptyBody = isEmptyBody
    }
}
