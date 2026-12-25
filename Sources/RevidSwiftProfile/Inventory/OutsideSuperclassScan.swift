import RevidCore

/// D21: decides, from the package's other targets, whether a class that is an XCTest class only by assumption is one.
///
/// It asks only where the answer can change a row: about a class that was, or is now, an XCTest class for another
/// reason, one that may be such a class renamed, and a superclass whose module changed. Each superclass is looked up
/// at both revisions, so another class that names it reads the same at both.
struct OutsideSuperclassScan {
    /// One assumed class, and the superclasses its chains leave the target with.
    private struct Use {
        var module: String
        var classPath: String
        var superclasses: Set<OutsideSuperclass>

        var names: Set<String> { Set(superclasses.map(\.name)) }
    }

    /// A superclass's name, or a class's path, in one test target.
    private struct Name: Hashable {
        var module: String
        var name: String
    }

    /// The modules each file imports (``ImportedModules``).
    private typealias Imports = [String: [String: Bool]]

    private var asked: Set<Name> = []

    /// Reads the superclasses that certainly are no test classes as such in both scans.
    static func apply(base: inout RevisionScan, head: inout RevisionScan, package: PackageSwiftFiles) throws {
        let (before, after) = (uses(in: base), uses(in: head))
        guard !before.isEmpty || !after.isEmpty else {
            return
        }
        var scan = Self()
        scan.askAboutClasses(after, in: head, others: before, in: base)
        scan.askAboutClasses(before, in: base, others: after, in: head)
        try scan.askAboutChanges([(before, base), (after, head)], package: package)
        guard !scan.asked.isEmpty else {
            return
        }
        base.setPlainSuperclasses(try scan.plainNames(before, in: base, files: package.files(.base)))
        head.setPlainSuperclasses(try scan.plainNames(after, in: head, files: package.files(.head)))
    }

    private static func uses(in scan: RevisionScan) -> [Use] {
        scan.modules.flatMap { module in
            module.index.assumedClasses.sorted().map { path in
                Use(
                    module: module.module, classPath: path,
                    superclasses: module.index.ancestry(ofClass: path).outside
                )
            }
        }
    }

    /// Of the files that name the superclasses of `uses`.
    private static func imports(for uses: [Use], in scan: RevisionScan) -> Imports {
        let naming = Set(uses.flatMap(\.superclasses).map(\.file))
        let files = scan.files.values.joined().filter { naming.contains($0.path) }
        return Dictionary(uniqueKeysWithValues: files.map { ($0.path, ImportedModules.names(in: $0.tree)) })
    }

    /// The classes whose superclass is another one at the other revision, and new ones where an XCTest class is gone.
    private mutating func askAboutClasses(
        _ uses: [Use], in scan: RevisionScan, others: [Use], in other: RevisionScan
    ) {
        let isAnyClassGone = other.modules.contains { module in
            let declarations = scan.module(module.module)?.index.declarations
            return module.index.xctestClasses.contains { declarations?[$0] == nil }
        }
        let namesAtOther = Dictionary(uniqueKeysWithValues: others.map { use in
            (Name(module: use.module, name: use.classPath), use.names)
        })
        for use in uses {
            let index = other.module(use.module)?.index
            let isAsked: Bool = if index?.xctestClasses.contains(use.classPath) == true {
                namesAtOther[Name(module: use.module, name: use.classPath)] != use.names
            } else {
                isAnyClassGone && index?.declarations[use.classPath] == nil
            }
            if isAsked {
                asked.formUnion(use.names.map { Name(module: use.module, name: $0) })
            }
        }
    }

    /// The superclasses whose name, or `XCTestCase`, is in a changed file of a target that a file naming them imports.
    /// Only those targets' changed files are read, both revisions' at once.
    private mutating func askAboutChanges(
        _ sides: [(uses: [Use], scan: RevisionScan)], package: PackageSwiftFiles
    ) throws {
        let changed = [package.changedFiles(.base), package.changedFiles(.head)]
        let files = Self.nonTestFiles(of: changed)
        guard !files.isEmpty else {
            return
        }
        var targets: [Name: Set<String>] = [:]
        for (uses, scan) in sides {
            let imports = Self.imports(for: uses, in: scan)
            for use in uses {
                for superclass in use.superclasses {
                    let imported = Set((imports[superclass.file] ?? [:]).keys)
                    targets[Name(module: use.module, name: superclass.name), default: []].formUnion(imported)
                }
            }
        }
        targets = targets.filter { !asked.contains($0.key) }.mapValues { $0.intersection(files.keys) }
        let read = Set(targets.values.joined()).sorted().flatMap { files[$0] ?? [] }
        guard !read.isEmpty else {
            return
        }
        let texts = try changed[0].texts(of: read)
        for (name, modules) in targets {
            let type = PackageTypeLookup.typeName(name.name)
            let isNamed = modules.contains { module in
                (files[module] ?? []).contains { file in
                    texts[file.sha]?.contains(type) == true || texts[file.sha]?.contains("XCTestCase") == true
                }
            }
            if isNamed { asked.insert(name) }
        }
    }

    /// The files of the targets that are no test target, by module.
    private static func nonTestFiles(of revisions: [RevisionSwiftFiles]) -> [String: [RevisionSwiftFiles.File]] {
        var files: [String: [RevisionSwiftFiles.File]] = [:]
        for revision in revisions {
            for file in revision.files where file.place.pathClass != .test {
                if let module = revision.module(of: file) { files[module, default: []].append(file) }
            }
        }
        return files
    }

    /// Per module, the asked names that are no test class wherever the module names them. `files` are the revision's.
    private func plainNames(
        _ uses: [Use], in scan: RevisionScan, files: RevisionSwiftFiles
    ) throws -> [String: Set<String>] {
        var types = PackageTypeLookup(files)
        let imports = Self.imports(for: uses, in: scan)
        var answers: [Name: Bool] = [:]
        for use in uses {
            for superclass in use.superclasses {
                let name = Name(module: use.module, name: superclass.name)
                guard asked.contains(name), answers[name] != false else { continue }
                answers[name] = try types.isPlain(superclass.name, imported: imports[superclass.file] ?? [:])
            }
        }
        return answers.reduce(into: [:]) { plain, answer in
            if answer.value {
                plain[answer.key.module, default: []].insert(answer.key.name)
            }
        }
    }
}
