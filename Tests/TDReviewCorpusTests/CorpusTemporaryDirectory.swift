import Foundation
@testable import TDReviewCorpus

/// A fresh corpus directory under the temporary directory, holding the committed contamination list.
struct CorpusTemporaryDirectory {
    let url: URL

    var store: CorpusStore { CorpusStore(root: url) }

    init(contamination: [String] = []) throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-corpus-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try store.writeJSON(ContaminationList(repositories: contamination), to: store.contaminationURL)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
