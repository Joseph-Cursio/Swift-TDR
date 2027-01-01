import Foundation
import TDReviewCore

/// VA-9 (e), static and cheap: the files of a revision that declare a libFuzzer entry point,
/// `@_cdecl("LLVMFuzzerTestOneInput")`, anywhere in its tree, so nested packages count too. `git grep`
/// reads the committed objects (NFR-4) as text and reads no attribute (binary, `-diff`, textconv), so
/// neither the clone's checkout nor its `.git/info/attributes` changes the answer; a submodule's files
/// are not in the tree and are not scanned. Names are spelled per D22. It gates nothing in v1 and is
/// recorded only to size any later fuzz question.
struct FuzzTargetScan {
    /// The attribute, with any blanks inside its parentheses (POSIX extended syntax, as `git grep -E`
    /// reads it).
    static let pattern = #"@_cdecl\([[:space:]]*"LLVMFuzzerTestOneInput"[[:space:]]*\)"#

    let git: CorpusGit
    /// The clone.
    let root: String

    /// The Swift files at `revision` that declare the entry point, sorted (NFR-1). `git grep` exits 1
    /// when nothing matches; any other failure throws.
    func files(at revision: String) throws -> [String] {
        let arguments = [
            "grep", "-l", "-z", "--text", "-E", "-e", Self.pattern, revision, "--", "*.swift",
        ]
        let output = try git.run(arguments, in: root)
        switch output.exitStatus {
        case 0:
            break

        case 1:
            return []

        default:
            throw GitError(command: ["-C", root] + arguments, exitStatus: output.exitStatus, stderr: output.stderr)
        }
        let prefix = revision + ":"
        var files: [String] = []
        for name in output.stdout.split(separator: 0) {
            // D22: a name that is not UTF-8 is spelled with octal escapes, as `GitRepository.tree` spells it.
            let path = PathSpelling.spell(name).text
            files.append(path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path)
        }
        return files.sorted()
    }
}
