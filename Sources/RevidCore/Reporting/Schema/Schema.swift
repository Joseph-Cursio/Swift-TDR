/// The JSON Schema subset RP-5's schema uses (E53): `type`, `properties`, `required`,
/// `additionalProperties: false`, `items`, `enum`, `minimum`, `$ref` and `$defs`, with
/// `description` as annotation. Every object is closed, so a field the encoder adds or drops
/// fails validation until the schema says so.
public enum Schema {
    /// Any string.
    public static let string = JSONValue.object(["type": .string("string")])
    /// A count, a line or a tier: never negative.
    public static let count = JSONValue.object(["type": .string("integer"), "minimum": .integer(0)])
    /// `true` or `false`.
    public static let boolean = JSONValue.object(["type": .string("boolean")])
    /// Any JSON number (a match score or threshold, ID-6).
    public static let number = JSONValue.object(["type": .string("number")])
    /// The boolean `false` and nothing else: a fact the document states for a reader to check (WL-6).
    public static let alwaysFalse = JSONValue.object(["type": .string("boolean"), "enum": .array([.bool(false)])])
    /// An integer or `null` (an unknown trial budget).
    public static let optionalCount = JSONValue.object([
        "type": .array([.string("integer"), .string("null")]), "minimum": .integer(0),
    ])

    /// `schema` with a `description` annotation, for a property whose meaning needs stating.
    public static func described(_ schema: JSONValue, _ description: String) -> JSONValue {
        guard case .object(var members) = schema else {
            return schema
        }
        members["description"] = .string(description)
        return .object(members)
    }

    /// A closed object with `properties`.
    public static func object(_ description: String, _ properties: [String: SchemaProperty]) -> JSONValue {
        .object([
            "type": .string("object"),
            "description": .string(description),
            "properties": .object(properties.mapValues(\.schema)),
            "required": .array(properties.filter(\.value.isRequired).keys.sorted().map(JSONValue.string)),
            "additionalProperties": .bool(false),
        ])
    }

    /// An array whose every element matches `items`.
    public static func array(_ items: JSONValue) -> JSONValue {
        .object(["type": .string("array"), "items": items])
    }

    /// A string from `values`, sorted (NFR-1).
    public static func oneOf(_ values: [String]) -> JSONValue {
        .object(["type": .string("string"), "enum": .array(Array(Set(values)).sorted().map(JSONValue.string))])
    }

    /// A string from a raw-value enum's cases.
    public static func cases<T: CaseIterable & RawRepresentable>(_: T.Type) -> JSONValue where T.RawValue == String {
        oneOf(T.allCases.map(\.rawValue))
    }

    /// A reference to `$defs/<name>`.
    public static func ref(_ name: String) -> JSONValue {
        .object(["$ref": .string("#/$defs/\(name)")])
    }
}
