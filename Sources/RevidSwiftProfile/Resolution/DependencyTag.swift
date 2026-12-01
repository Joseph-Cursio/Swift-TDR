/// EX-10: one tag in a dependency's repository, as `git for-each-ref` lists it.
struct DependencyTag: Hashable, Sendable {
    let name: String
    /// Seconds since 1970: the tagger's date for an annotated tag, the commit's for a light one
    /// (git's `creatordate`).
    let date: Int
    /// The commit the tag names.
    let revision: String

    /// The tags in `git for-each-ref` output written with ``format``; other lines are skipped.
    static func parse(_ output: String) -> [Self] {
        output.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 4, let seconds = Int(fields[1]), !fields[0].isEmpty else {
                return nil
            }
            let commit = fields[3].isEmpty ? fields[2] : fields[3]
            return Self(name: fields[0], date: seconds, revision: commit)
        }
    }

    /// `git for-each-ref --format`: name, creator date, object, and the commit an annotated tag peels to.
    static let format = "%(refname:strip=2)%09%(creatordate:unix)%09%(objectname)%09%(*objectname)"
}
