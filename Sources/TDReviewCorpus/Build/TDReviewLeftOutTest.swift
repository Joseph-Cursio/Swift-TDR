/// A test that EX-4's repair left out of its file, in TD-Review's report (E145).
struct TDReviewLeftOutTest: Decodable, Hashable, Sendable {
    var file: String
}
