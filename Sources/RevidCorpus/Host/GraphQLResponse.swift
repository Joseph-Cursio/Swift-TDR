/// A GraphQL response body: `data` and `errors`, either possibly absent.
struct GraphQLResponse<Payload: Decodable>: Decodable {
    /// The payload.
    var data: Payload?
    /// The errors.
    var errors: [GraphQLError]?
}
