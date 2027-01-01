/// E146 (#108): which test files import something else than they did, so that what a test or helper in them calls may
/// be another module's.
struct ImportChanges {
    private let base: [String: [FileImport]]
    private let head: [String: [FileImport]]
    /// The `@_exported` imports by target, which every file of it has too.
    private let baseExports: [String: [FileImport]]
    private let headExports: [String: [FileImport]]

    init(base: InventorySnapshot, head: InventorySnapshot) {
        self.base = base.imports
        self.head = head.imports
        baseExports = Dictionary(grouping: base.imports.values.joined().filter(\.isExported), by: \.target)
        headExports = Dictionary(grouping: head.imports.values.joined().filter(\.isExported), by: \.target)
    }

    /// The cause for code that was in `baseFile` and is in `headFile`: `imports` for the same file, or a renamed one.
    /// With `isMoved`, any two files: a helper that moved has the imports of the file it is in now, whose own needn't
    /// have changed, so that file is a `helper` cause.
    func cause(from baseFile: String, to headFile: String, isMoved: Bool = false) -> SupportCause? {
        let isSameFile = baseFile == headFile || (head[baseFile] == nil && base[headFile] == nil)
        guard isSameFile || isMoved, let old = base[baseFile], let new = head[headFile],
              // Else only what the target exports can differ, which has its own cause.
              Set(old.map(\.subject)) != Set(new.map(\.subject)),
              FileImport.mayRedirect(
                from: old + Self.exports(baseExports, for: old), to: new + Self.exports(headExports, for: new)
              ) else {
            return nil
        }
        return SupportCause(kind: isSameFile ? .imports : .helper, path: headFile)
    }

    /// The targets whose `@_exported` imports changed so, each with a cause for every file that has another one now, or
    /// that had one which is gone: every file of the target sees what those import.
    var exported: [(target: String, cause: SupportCause)] {
        headExports.flatMap { target, new -> [(target: String, cause: SupportCause)] in
            let old = baseExports[target] ?? []
            guard FileImport.mayRedirect(from: old, to: new) else { return [] }
            let gained = Self.files(head, exporting: new, butNot: old)
            let files = gained.isEmpty ? Self.files(base, exporting: old, butNot: new) : gained
            return files.map { (target, SupportCause(kind: .imports, path: $0)) }
        }
    }

    /// The causes of one test: its own file, and those of the assertion helpers that are read as part of it (E106).
    /// None for a test that moved to another target, whose files import other modules anyway: what its names reach
    /// there is compared instead (``SupportReachChange``).
    func causes(base: InventoryEntry, head: InventoryEntry) -> [SupportCause] {
        guard base.key.module == head.key.module else { return [] }
        var causes = [cause(from: base.file, to: head.file)]
        let helpers = head.fold?.helpers ?? []
        for helper in helpers {
            let old = (base.fold?.helpers ?? []).filter { $0.name == helper.name }.map(\.file)
            let new = helpers.filter { $0.name == helper.name }.map(\.file)
            // It stayed in its file, or came from one that no longer has it.
            let sources = old.contains(helper.file) ? [helper.file] : old.removingOccurrences(of: new)
            causes += sources.map { cause(from: $0, to: helper.file, isMoved: $0 != helper.file) }
        }
        return causes.compactMap(\.self)
    }

    private static func exports(_ exports: [String: [FileImport]], for file: [FileImport]) -> [FileImport] {
        file.first.flatMap { exports[$0.target] } ?? []
    }

    private static func files(
        _ imports: [String: [FileImport]], exporting some: [FileImport], butNot others: [FileImport]
    ) -> [String] {
        let subjects = Set(some.map(\.subject)).subtracting(others.map(\.subject))
        let target = some.first?.target
        return imports.filter { _, file in
            file.contains { $0.isExported && $0.target == target && subjects.contains($0.subject) }
        }
        .keys.sorted()
    }
}
