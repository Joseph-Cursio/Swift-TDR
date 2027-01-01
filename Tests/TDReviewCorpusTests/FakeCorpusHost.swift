import Foundation
@testable import TDReviewCorpus

/// A ``CorpusHost`` answering from canned JSON; it records every request and never touches the network.
final class FakeCorpusHost: CorpusHost {
    private let answerGraphQL: (String) throws -> Data
    private let rawAnswers: [String: Data]
    private(set) var queries: [String] = []
    private(set) var rawRequests: [String] = []

    /// A host answering GraphQL with `graphQL` and REST paths from `raw`.
    init(raw: [String: Data] = [:], graphQL: @escaping (String) throws -> Data = { _ in
        throw CorpusError.host("no canned GraphQL answer")
    }) {
        rawAnswers = raw
        answerGraphQL = graphQL
    }

    func graphQL(query: String) throws -> Data {
        queries.append(query)
        return try answerGraphQL(query)
    }

    func raw(path: String, accept _: String) throws -> Data {
        rawRequests.append(path)
        guard let data = rawAnswers[path] else {
            throw CorpusError.host("no canned answer for \(path)")
        }
        return data
    }
}
