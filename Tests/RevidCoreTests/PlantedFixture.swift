import Foundation

/// A committed planted fixture under `docs/conformance/planted/<id>/` (§13.3, E96): a `base/` tree,
/// one directory per variant holding a `head/` overlay and optionally a `base/` overlay, and the
/// answer key `expect.json`.
struct PlantedFixture: Sendable {
    /// The repository's `docs/conformance/planted`.
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("docs/conformance/planted", isDirectory: true)

    /// Author and committer date of both commits, so the SHAs are the same on every run (NFR-1).
    static let commitDate = "2025-01-01T12:00:00Z"

    let directory: URL
    let expectation: PlantedExpectation

    var id: String { directory.lastPathComponent }

    /// The fixture directories, sorted by name (every directory holding an `expect.json`).
    static func directories() -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.sorted()
            .map { root.appendingPathComponent($0, isDirectory: true) }
            .filter { FileManager.default.fileExists(atPath: $0.appendingPathComponent("expect.json").path) }
    }

    /// Every fixture that parses, sorted by name. The format tests report the ones that do not.
    static func all() -> [Self] {
        directories().compactMap { try? Self(directory: $0) }
    }

    init(directory: URL) throws {
        self.directory = directory
        expectation = try PlantedExpectation.decode(Data(contentsOf: directory.appendingPathComponent("expect.json")))
    }

    /// The regular files under `tree`, as paths relative to it, sorted; `.DS_Store` is skipped.
    static func files(in tree: URL) -> [String] {
        guard let enumerator = FileManager.default.enumerator(
            at: tree, includingPropertiesForKeys: [.isRegularFileKey]
        ) else {
            return []
        }
        let base = tree.resolvingSymlinksInPath().path + "/"
        var paths: [String] = []
        for case let url as URL in enumerator where url.lastPathComponent != ".DS_Store" {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else {
                continue
            }
            let full = url.resolvingSymlinksInPath().path
            if full.hasPrefix(base) {
                paths.append(String(full.dropFirst(base.count)))
            }
        }
        return paths.sorted()
    }

    /// Commits `variant`'s base and head into `git`; returns the two SHAs.
    func commit(_ variant: PlantedVariant, into git: GitFixture) throws -> (base: String, head: String) {
        try copy(directory.appendingPathComponent("base"), into: git)
        try copy(directory.appendingPathComponent(variant.name).appendingPathComponent("base"), into: git)
        let base = try git.commit("base", date: Self.commitDate)
        try copy(directory.appendingPathComponent(variant.name).appendingPathComponent("head"), into: git)
        for path in variant.deleteAtHead ?? [] {
            try git.delete(path)
        }
        let head = try git.commit("head", date: Self.commitDate)
        return (base, head)
    }

    /// Copies every file of `tree` (if it exists) over the repository's working tree.
    private func copy(_ tree: URL, into git: GitFixture) throws {
        for path in Self.files(in: tree) {
            try git.write(path, Data(contentsOf: tree.appendingPathComponent(path)))
        }
    }
}
