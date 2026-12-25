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

    private struct Name: Hashable {
        var module: String
        var name: String
    }

    private var asked: Set<Name> = []

    /// Reads the superclasses that certainly are no test classes as such in both scans.
    static func apply(
        base: inout RevisionScan, head: inout RevisionScan, package: (Revision) -> RevisionSwiftFiles
    ) throws {
        let (before, after) = (uses(in: base), uses(in: head))
        guard !before.isEmpty || !after.isEmpty else {
            return
        }
        var scan = Self()
        scan.askAboutClasses(after, in: head, others: before, in: base)
        scan.askAboutClasses(before, in: base, others: after, in: head)
        var (baseTypes, headTypes) = (PackageTypeLookup(package(.base)), PackageTypeLookup(package(.head)))
        for (uses, revision) in [(before, base), (after, head)] {
            try scan.askAboutChanges(uses, in: revision, base: baseTypes.files, head: headTypes.files)
        }
        guard !scan.asked.isEmpty else {
            return
        }
        base.setPlainSuperclasses(try scan.plainNames(before, in: base, types: &baseTypes))
        head.setPlainSuperclasses(try scan.plainNames(after, in: head, types: &headTypes))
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

    private static func imports(of file: String, module: String, in scan: RevisionScan) -> Set<String> {
        let tree = scan.files[module]?.first { $0.path == file }?.tree
        return tree.map(ImportedModules.names) ?? []
    }

    /// The classes whose superclass is another one at the other revision, and new ones where an XCTest class is gone.
    private mutating func askAboutClasses(
        _ uses: [Use], in scan: RevisionScan, others: [Use], in other: RevisionScan
    ) {
        let isAnyClassGone = other.modules.contains { module in
            let declarations = scan.module(module.module)?.index.declarations
            return module.index.xctestClasses.contains { declarations?[$0] == nil }
        }
        for use in uses {
            let index = other.module(use.module)?.index
            let isAsked: Bool = if index?.xctestClasses.contains(use.classPath) == true {
                others.first { $0.module == use.module && $0.classPath == use.classPath }?.names != use.names
            } else {
                isAnyClassGone && index?.declarations[use.classPath] == nil
            }
            if isAsked {
                asked.formUnion(use.names.map { Name(module: use.module, name: $0) })
            }
        }
    }

    /// The superclasses whose name, or `XCTestCase`, is in a changed file of a target the class's file imports.
    private mutating func askAboutChanges(
        _ uses: [Use], in scan: RevisionScan, base: RevisionSwiftFiles, head: RevisionSwiftFiles
    ) throws {
        let blobs = { (files: RevisionSwiftFiles) in Set(files.files.map { [$0.path, $0.sha] }) }
        let changed = blobs(base).symmetricDifference(blobs(head))
        guard !changed.isEmpty else {
            return
        }
        var texts: [String: [String]] = [:]
        for use in uses {
            for superclass in use.superclasses {
                let name = Name(module: use.module, name: superclass.name)
                guard !asked.contains(name) else { continue }
                let imported = Self.imports(of: superclass.file, module: use.module, in: scan)
                for module in imported where texts[module] == nil {
                    texts[module] = try [base, head].flatMap { files in
                        try files.sources { file in
                            changed.contains([file.path, file.sha]) && files.module(of: file) == module
                        }
                        .map(\.contents)
                    }
                }
                let type = PackageTypeLookup.typeName(superclass.name)
                if imported.contains(where: { module in
                    texts[module]?.contains { $0.contains(type) || $0.contains("XCTestCase") } == true
                }) {
                    asked.insert(name)
                }
            }
        }
    }

    /// Per module, the asked names that are no test class wherever the module names them.
    private func plainNames(
        _ uses: [Use], in scan: RevisionScan, types: inout PackageTypeLookup
    ) throws -> [String: Set<String>] {
        var answers: [Name: Bool] = [:]
        for use in uses {
            for superclass in use.superclasses {
                let name = Name(module: use.module, name: superclass.name)
                guard asked.contains(name), answers[name] != false else { continue }
                let imported = Self.imports(of: superclass.file, module: use.module, in: scan)
                answers[name] = try types.isPlain(superclass.name, imported: imported)
            }
        }
        return answers.reduce(into: [:]) { plain, answer in
            if answer.value {
                plain[answer.key.module, default: []].insert(answer.key.name)
            }
        }
    }
}
