/// One property of an object schema: its schema and whether every document writes it. Optional
/// properties are left out when absent (E53).
public struct SchemaProperty: Hashable, Sendable {
    public var schema: JSONValue
    public var isRequired: Bool

    /// A property every document writes.
    public static func required(_ schema: JSONValue) -> Self {
        Self(schema: schema, isRequired: true)
    }

    /// A property left out when absent.
    public static func optional(_ schema: JSONValue) -> Self {
        Self(schema: schema, isRequired: false)
    }
}
