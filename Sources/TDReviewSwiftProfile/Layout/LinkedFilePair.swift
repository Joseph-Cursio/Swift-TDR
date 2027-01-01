import TDReviewCore

/// D20: both revisions' ``LinkedFileNames``, and what classification leaves out because of them.
///
/// A path can be another path of a named file at one revision and a file of its own at the other: `Sub/A.swift` with
/// `exclude: ["Sub"]`, when only one revision has `Link -> Sub`. Leaving it out at the first alone would make an
/// untouched file look added or deleted, so each method asks about both.
struct LinkedFilePair {
    let base: LinkedFileSide
    let head: LinkedFileSide
    let baseNames: LinkedFileNames
    let headNames: LinkedFileNames

    init(base: LinkedFileSide, head: LinkedFileSide) {
        self.base = base
        self.head = head
        (baseNames, headNames) = LinkedFileNames.names(base: base, head: head)
    }

    /// Whether the changed path `path`, relative to the package root, is listed: unless each revision that has it
    /// compiles it under another name. An excluded or resource path always is, since a test can read the file by it.
    func lists(_ path: String) -> Bool {
        (base.sha(of: path) != nil && (baseNames.isName(path) || !base.compiles(path)))
            || (head.sha(of: path) != nil && (headNames.isName(path) || !head.compiles(path)))
    }

    /// Each side's blobs, keyed by repository-relative path, for reading the test sources: every file a target compiles
    /// once, by its name. A path neither revision compiles stays while either has a file that goes by it, so that D6
    /// can tell that the text left out is the same at both.
    func sourceBlobs() -> (base: [String: String], head: [String: String]) {
        guard !baseNames.isEmpty || !headNames.isEmpty else {
            return (base.tree.blobs, head.tree.blobs)
        }
        return (
            base.blobs { baseNames.isName($0) || (headNames.isName($0) && isLeftOut($0)) },
            head.blobs { headNames.isName($0) || (baseNames.isName($0) && isLeftOut($0)) }
        )
    }

    /// Whether both revisions have `path` and neither compiles it.
    private func isLeftOut(_ path: String) -> Bool {
        base.sha(of: path) != nil && head.sha(of: path) != nil && !base.compiles(path) && !head.compiles(path)
    }
}
