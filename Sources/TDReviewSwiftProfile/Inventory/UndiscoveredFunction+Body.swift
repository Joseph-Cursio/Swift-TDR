import SwiftSyntax
import TDReviewCore

extension UndiscoveredFunction {
    /// D6: a function by its syntax.
    init(key: TestKey, file: String, body: CodeBlockSyntax) {
        self.init(
            key: key, file: file, bodyHash: BodyHasher.hash(body), isEmptyBody: TestEntryFactory.isEmpty(body)
        )
    }
}
