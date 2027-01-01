import TDReviewCore

public extension SwiftBodyComparator {
    /// E142: what the assertions' subjects name, also through the locals they use, as far as production code declares a
    /// function or a property that the use can mean. Without the package's files there is nothing to go by.
    func checkedNames(of test: InventoryEntry) -> Set<String> {
        guard let declarations else {
            return []
        }
        let body = test.comparedBody
        var texts = Dictionary(body.bindings.map { ($0.id, $0) }) { first, _ in first }
        // Each subject as one more local, so that it is read as a local's value is.
        let firstID = (texts.keys.max() ?? 0) + 1
        for (offset, assertion) in body.assertions.enumerated() {
            let id = firstID + offset
            texts[id] = LocalBindingFact(id: id, name: "", definition: assertion.subject)
        }
        let names = CalledNames.all(in: texts)
        let checked = body.assertions.indices.compactMap { names[firstID + $0] }
        return checked.reduce(into: []) { $0.formUnion(declarations.productionMembers(in: $1.called())) }
    }
}
