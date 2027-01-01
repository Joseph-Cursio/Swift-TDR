/// E119: how many of one tree's tests share a key, with and without ID-3's tie-breaker.
struct DeclarationCounts {
    private var exact: [TestKey: Int] = [:]
    private var bare: [TestKey: Int] = [:]

    /// - Parameter keys: the key of every row that has the test in this tree, repeats included.
    init(_ keys: [TestKey]) {
        for key in keys {
            exact[key, default: 0] += 1
            bare[key.withoutTieBreaker, default: 0] += 1
        }
    }

    func declaration(_ key: TestKey?, span: LineSpan?) -> TestDeclaration? {
        key.map { key in
            TestDeclaration(
                key: key, span: span, namesakes: bare[key.withoutTieBreaker] ?? 1, twins: exact[key] ?? 1
            )
        }
    }
}
