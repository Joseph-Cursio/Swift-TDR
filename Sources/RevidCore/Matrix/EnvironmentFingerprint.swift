/// EX-10: what an arm ran under. Cells whose fingerprints differ are never compared.
///
/// Fields are named (`os`, `architecture`, `toolchain`, `locale`, `timeZone`, `pinned`,
/// `channels`) and kept sorted by name.
public struct EnvironmentFingerprint: Hashable, Sendable, Codable {
    public struct Field: Hashable, Sendable, Codable {
        public var name: String
        public var value: String

        public init(name: String, value: String) {
            self.name = name
            self.value = value
        }
    }

    public var fields: [Field]

    public init(_ values: [String: String]) {
        fields = values.map { Field(name: $0.key, value: $0.value) }.sorted { $0.name < $1.name }
    }

    public subscript(name: String) -> String? {
        fields.first { $0.name == name }?.value
    }

    /// The names of the fields that differ between the two fingerprints, sorted.
    public func differences(from other: Self) -> [String] {
        let names = Set(fields.map(\.name)).union(other.fields.map(\.name))
        return names.filter { self[$0] != other[$0] }.sorted()
    }
}
