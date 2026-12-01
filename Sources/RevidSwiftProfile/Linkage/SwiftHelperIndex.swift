import RevidCore

/// WL-1, E45: the helpers of one test target, by name: every non-test function, initializer
/// (named by its type), subscript and property declaration in the target's files and in the
/// files of the SW-10 test-support targets it depends on.
struct SwiftHelperIndex: Hashable, Sendable {
    /// The declaration kinds a test reaches by name.
    static let helperKinds: Set<String> = ["function", "initializer", "operator", "property", "subscript"]

    /// Name → its declarations.
    private(set) var declarations: [String: [SwiftHelperDeclaration]] = [:]

    /// The helpers declared in `files`, read from their `indexes`, leaving out the declarations
    /// in `tests` (the inventory's test functions, by file and span).
    init(files: [String], indexes: [String: SwiftDeclarationIndex], tests: Set<SwiftHelperDeclaration>) {
        for file in Set(files).sorted() {
            let declared = indexes[file]?.declarations ?? []
            for declaration in declared where Self.helperKinds.contains(declaration.symbol.kind) {
                let helper = SwiftHelperDeclaration(file: file, span: declaration.span)
                guard !tests.contains(helper) else { continue }
                declarations[declaration.symbol.name, default: []].append(helper)
            }
        }
    }

    /// E45: `names` with every name the helpers they reach reference, followed transitively by
    /// name. Each declaration is read once (a visited set), so cycles end; there is no depth cap.
    func closure(of names: Set<String>, references: [String: SwiftFileReferences]) -> Set<String> {
        var reached = names
        var pending = names.sorted()
        var visited: Set<SwiftHelperDeclaration> = []
        while let name = pending.popLast() {
            for helper in declarations[name] ?? [] where visited.insert(helper).inserted {
                let found = references[helper.file]?.names(in: [helper.span]) ?? []
                for next in found where reached.insert(next).inserted {
                    pending.append(next)
                }
            }
        }
        return reached
    }
}
