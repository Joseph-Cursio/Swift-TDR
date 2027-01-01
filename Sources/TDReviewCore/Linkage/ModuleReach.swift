/// C4 (static arm) and WL-1's module filter (E45, E47): the production targets each test
/// target reaches through its transitive dependencies (D19).
public struct ModuleReach: Hashable, Sendable, Codable {
    /// Test module → the production modules it reaches, sorted. JSON keys are sorted by the encoder.
    public var reach: [String: [String]]

    public init(reach: [String: [String]]) {
        self.reach = reach.mapValues { Array(Set($0)).sorted() }
    }

    /// The production modules `testModule` reaches; `nil` when the test module is unknown.
    public func modules(reachedBy testModule: String) -> [String]? {
        reach[testModule]
    }
}
