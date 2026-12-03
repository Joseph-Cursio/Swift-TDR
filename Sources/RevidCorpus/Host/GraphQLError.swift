/// One entry of a GraphQL response's `errors`.
struct GraphQLError: Decodable, Hashable, Sendable {
    /// One step of an error's `path`: a field name or alias, or a list index.
    private struct PathStep: Decodable {
        var text: String

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let index = try? container.decode(Int.self) {
                text = String(index)
            } else {
                text = try container.decode(String.self)
            }
        }
    }

    private enum CodingKeys: String, CodingKey {
        case message, type, path
    }

    /// GitHub's message.
    var message: String
    /// GitHub's error type (`NOT_FOUND`, ...), when given.
    var type: String?
    /// The path of the field it concerns; its first step is the alias.
    var path: [String]

    init(message: String, type: String?, path: [String]) {
        self.message = message
        self.type = type
        self.path = path
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
        type = try container.decodeIfPresent(String.self, forKey: .type)
        path = try container.decodeIfPresent([PathStep].self, forKey: .path)?.map(\.text) ?? []
    }
}
