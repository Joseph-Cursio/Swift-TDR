import SwiftParser
import TDReviewCore

/// D6: which functions of head's files in no target (``FilesOutsideTargets``) are evidence that a lost test file
/// moved there. A file name and a test's name are often shared, as Xcode's templates share them, so the file has to
/// hold the lost file's text, or a test of it with the same name and an identical body that calls something
/// (``WorkingBodies``).
enum MovedFileCheck {
    /// A test as its file declares it: `file` is the file's name alone.
    private struct Test: Hashable {
        var module: String
        var file: Substring
        var name: String
        var bodyHash: String
    }

    /// A function the file already declared at base, whatever its body was, is no evidence either.
    static func apply(
        base: InventorySnapshot, baseFiles: RevisionFiles, head: inout InventorySnapshot, headFiles: RevisionFiles
    ) {
        let modules = headFiles.formerModules
        guard !modules.isEmpty else {
            return
        }
        let before = Dictionary(grouping: base.unbuilt, by: \.file).mapValues { Set($0.map(\.key)) }
        head.unbuilt.removeAll { modules[$0.file] != nil && before[$0.file]?.contains($0.key) == true }

        var moved: Set<String> = []
        for file in headFiles.unbuilt {
            guard let module = modules[file.path] else { continue }
            let isCopy = baseFiles.built.contains { lost in
                name(lost.path) == name(file.path) && lost.contents == file.contents
                    && baseFiles.testModule(lost.path) == module
            }
            if isCopy { moved.insert(file.path) }
        }
        let tests = Set(base.entries.map { entry in
            Test(module: entry.key.module, file: name(entry.file), name: entry.key.name, bodyHash: entry.bodyHash)
        })
        let candidates = headFiles.unbuilt.filter { modules[$0.path] != nil }
        let working = Dictionary(uniqueKeysWithValues: candidates.map { file in
            (file.path, WorkingBodies.hashes(in: Parser.parse(source: file.contents)))
        })
        for function in head.unbuilt where working[function.file]?.contains(function.bodyHash) == true {
            let key = function.key
            let test = Test(
                module: key.module, file: name(function.file), name: key.name, bodyHash: function.bodyHash
            )
            if tests.contains(test) { moved.insert(function.file) }
        }
        head.unbuilt.removeAll { modules[$0.file] != nil && !moved.contains($0.file) }
    }

    private static func name(_ path: String) -> Substring {
        path.split(separator: "/").last ?? ""
    }
}
