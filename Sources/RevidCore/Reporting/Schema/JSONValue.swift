/// A JSON value, for documents built in code (RP-5's schema, E53).
public indirect enum JSONValue: Hashable, Sendable, Encodable {
    case string(String)
    case integer(Int)
    case bool(Bool)
    case array([Self])
    case object([String: Self])
    case null

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .integer(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let values): try container.encode(values)
        case .object(let members): try container.encode(members)
        case .null: try container.encodeNil()
        }
    }
}
