import Foundation

/// How corpus files are written and read (NFR-1: two runs write the same bytes). JSON documents are
/// pretty-printed with sorted snake_case keys and a trailing newline; JSON Lines files hold one
/// compact sorted-keys object per line. Callers order arrays as each format states (sorted unless
/// stated; never sort `merge_parents`, whose first parent is the landed base).
public enum CorpusCoding {
    /// A pretty-printed JSON document with a trailing newline.
    public static func json(_ value: some Encodable) throws -> Data {
        var data = try encoder(pretty: true).encode(value)
        data.append(0x0A)
        return data
    }

    /// One compact JSON object per line, in the given order, each line ending in a newline.
    public static func jsonLines(_ values: [some Encodable]) throws -> Data {
        let encoder = encoder(pretty: false)
        var data = Data()
        for value in values {
            data.append(try encoder.encode(value))
            data.append(0x0A)
        }
        return data
    }

    /// Decodes a JSON document written by ``json(_:)``.
    public static func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
        try decoder().decode(type, from: data)
    }

    /// Decodes a JSON Lines file written by ``jsonLines(_:)``; blank lines are skipped.
    public static func decodeLines<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> [Value] {
        let decoder = decoder()
        return try data.split(separator: 0x0A).compactMap { line in
            let bytes = Data(line)
            guard bytes.contains(where: { ![0x20, 0x09, 0x0D].contains($0) }) else {
                return nil
            }
            return try decoder.decode(type, from: bytes)
        }
    }

    private static func encoder(pretty: Bool) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = pretty
            ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            : [.sortedKeys, .withoutEscapingSlashes]
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }
}
