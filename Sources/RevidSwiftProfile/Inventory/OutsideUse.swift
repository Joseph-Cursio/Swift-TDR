/// D9 (#48): how a test, and what it reaches, uses a name that nothing in its target declares.
struct OutsideUse {
    /// The files that use it.
    private(set) var files: Set<String> = []
    private var calls: Set<BareCall> = []
    /// It is used in another way too: passed as a value, an operator, a type.
    private var isMoreThanCalled = false

    mutating func add(_ name: String, in references: ContextReferences, file: String) {
        files.insert(file)
        let called = references.calls[name] ?? []
        calls.formUnion(called)
        isMoreThanCalled = isMoreThanCalled || called.isEmpty || references.valueNames.contains(name)
    }

    /// Whether one of the uses may be of a function with `signature`, or of anything else (`nil`).
    func mayBe(of signature: MemberSignature?) -> Bool {
        guard let signature, !isMoreThanCalled else { return true }
        return calls.contains(where: signature.mayAccept)
    }
}
