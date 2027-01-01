/// A test that EX-4's repair left out of its file, in revid's report (E145).
struct RevidLeftOutTest: Decodable, Hashable, Sendable {
    var file: String
}
