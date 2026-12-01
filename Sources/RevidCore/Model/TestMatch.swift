/// How a base test was matched to a head test (ID-5, ID-6).
public struct TestMatch: Hashable, Sendable, Codable {
    public enum Method: String, Hashable, Sendable, Codable, CaseIterable {
        /// Same key.
        case key
        /// Key changed, body identical: renamed or moved.
        case identicalBody = "identical-body"
        /// Similarity above threshold (SW-18, P1): `renamed?`.
        case similarity
        /// A user mapping file (ID-7, P1).
        case manual
    }

    public var method: Method
    public var score: Double
    public var threshold: Double

    public init(method: Method, score: Double, threshold: Double) {
        self.method = method
        self.score = score
        self.threshold = threshold
    }
}
