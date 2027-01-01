import TDReviewCore

/// WL-1, E45: the helpers of one test target, by name: every non-test function, initializer
/// (named by its type), subscript and property declaration in the target's files and in the
/// files of the SW-10 test-support targets it depends on.
struct SwiftHelperIndex {
    /// The declaration kinds a test reaches by name.
    static let helperKinds: Set<String> = ["function", "initializer", "operator", "property", "subscript"]

    /// Name → its declarations.
    private(set) var declarations: [String: [SwiftHelperDeclaration]] = [:]
    /// E123: the target's tests, which only a call reaches.
    private let calledTests: SwiftCalledTests

    /// The helpers declared in `files`, read from their `indexes`, leaving out the declarations
    /// in `tests` (the inventory's test functions, by file and span).
    init(
        files: [String],
        indexes: [String: SwiftDeclarationIndex],
        tests: Set<SwiftHelperDeclaration>,
        calledTests: SwiftCalledTests
    ) {
        self.calledTests = calledTests
        for file in Set(files).sorted() {
            let declared = indexes[file]?.declarations ?? []
            for declaration in declared where Self.helperKinds.contains(declaration.symbol.kind) {
                let helper = SwiftHelperDeclaration(file: file, span: declaration.span)
                guard !tests.contains(helper) else { continue }
                declarations[declaration.symbol.name, default: []].append(helper)
            }
        }
    }

    /// E45: the names on the lines of `spans` in `file`, with every name the helpers they reach and the tests they call
    /// (E123) reference, followed transitively. Each declaration is read once (a visited set), so cycles end; there is
    /// no depth cap.
    func names(
        in spans: [LineSpan], of file: String, references: [String: SwiftFileReferences]
    ) -> Set<String> {
        var reached: Set<String> = []
        var pending = spans.map { SwiftHelperDeclaration(file: file, span: $0) }
        var visited: Set<SwiftHelperDeclaration> = []
        while let place = pending.popLast() {
            guard visited.insert(place).inserted, let read = references[place.file] else { continue }
            for name in read.names(in: place.span, isCalled: place.isCalled) where reached.insert(name).inserted {
                pending += declarations[name] ?? []
            }
            guard !calledTests.isEmpty else { continue }
            for call in read.calls(in: place.span, isCalled: place.isCalled) {
                pending += calledTests.tests(calledBy: call, in: place.file)
            }
        }
        return reached
    }
}
