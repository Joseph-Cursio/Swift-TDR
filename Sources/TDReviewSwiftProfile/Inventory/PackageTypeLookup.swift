import SwiftParser
import SwiftSyntax
import TDReviewCore

/// D21: looks a superclass up in the package's targets, at one revision. A target's files are read when it is asked
/// about, and only those that contain a name on the way to `XCTestCase` are parsed.
struct PackageTypeLookup {
    let files: RevisionSwiftFiles
    private lazy var filesByModule = Dictionary(grouping: files.files) { files.module(of: $0) ?? "" }
    private var sources: [String: [SourceFile]] = [:]
    private var trees: [String: SourceFileSyntax] = [:]

    init(_ files: RevisionSwiftFiles) {
        self.files = files
    }

    /// The last name of a dotted type name: `Fixture` for `Support.Fixture`.
    static func typeName(_ name: String) -> String {
        name.split(separator: ".").last.map(String.init) ?? name
    }

    /// Whether the type `name`, used in a file that imports `imported`, certainly does not inherit from `XCTestCase`:
    /// an imported target of the package declares it where the file can see it (``DeclarationAccess``), and every chain
    /// above each such declaration ends in the package. A scoped import (`import class Support.Fixture`) of that name,
    /// or from such a target, may choose another declaration, so nothing is certain.
    mutating func isPlain(_ name: String, imported: ImportedModules) throws -> Bool {
        var visited: Set<String> = []
        return try isPlain(name, imported: imported, visited: &visited)
    }

    private mutating func isPlain(
        _ name: String, imported: ImportedModules, visited: inout Set<String>
    ) throws -> Bool {
        guard visited.insert(name).inserted else {
            return false
        }
        var candidates = Set(imported.isTestable.keys)
        var type = name
        if let dot = name.firstIndex(of: "."), candidates.contains(String(name[..<dot])) {
            candidates = [String(name[..<dot])]
            type = String(name[name.index(after: dot)...])
        }
        guard !imported.scopedNames.contains(type.split(separator: ".").first.map(String.init) ?? type) else {
            return false
        }
        var isDeclared = false
        for module in candidates.sorted() {
            let isTestable = imported.isTestable[module] == true
            guard let ancestry = try ancestry(of: type, in: module, isTestable: isTestable) else {
                continue
            }
            isDeclared = true
            guard !ancestry.reachesXCTestCase, !imported.scopedModules.contains(module) else {
                return false
            }
            for outside in ancestry.outside.sorted(by: { ($0.name, $0.file) < ($1.name, $1.file) }) {
                let next = ImportedModules(of: trees[outside.file])
                guard try isPlain(outside.name, imported: next, visited: &visited) else {
                    return false
                }
            }
        }
        return isDeclared
    }

    /// Where the chains above `type` leave `module`; `nil` when it declares no such type that the import sees.
    private mutating func ancestry(
        of type: String, in module: String, isTestable: Bool
    ) throws -> ModuleTypeIndex.Ancestry? {
        var names = Set(type.split(separator: ".").map(String.init))
        while true {
            let parsed = try parsedFiles(of: module, containing: names)
            guard let ancestry = ModuleTypeIndexer.index(parsed).ancestry(ofType: type, isTestable: isTestable) else {
                return nil
            }
            let more = names.union(ancestry.outside.map { Self.typeName($0.name) })
            guard more != names else {
                return ancestry
            }
            names = more
        }
    }

    private mutating func parsedFiles(
        of module: String, containing names: Set<String>
    ) throws -> [(path: String, tree: SourceFileSyntax)] {
        if sources[module] == nil {
            let own = Set(filesByModule[module] ?? [])
            sources[module] = try files.sources(where: own.contains)
        }
        return (sources[module] ?? []).filter { file in names.contains { file.contents.contains($0) } }.map { file in
            let tree = trees[file.path] ?? Parser.parse(source: file.contents)
            trees[file.path] = tree
            return (file.path, tree)
        }
    }
}
