/// D20: resolves symbolic links (mode `120000`) within one committed tree.
///
/// A link's target is read relative to the link's directory. Links in the middle of a
/// target path are followed too. Resolution fails for an absolute target, a target that
/// leaves the tree, one that is neither a regular file nor a directory of the tree (a
/// submodule or a missing path), and after more than ``maxHops`` links. A link to a
/// directory expands to every file under it (``expand(_:)``), except a link to its own
/// directory or an ancestor of it, the repository root included: that is a cycle and is never
/// expanded (``Expansion/enclosingDirectory``).
struct SymlinkResolver {
    /// What one link contributes (``expand(_:)``).
    enum Expansion: Equatable {
        /// The files the link contributes, keyed by their path under the link.
        case files([String: String])
        /// The link resolves to its own directory or an ancestor of it (the repository root
        /// included): expanding it would list the files around it again, so it is not followed.
        case enclosingDirectory
        /// The link does not resolve within the tree.
        case unresolved
    }

    /// D20: the most links followed for one path, and the deepest nesting of directory links
    /// expanded inside one another.
    static let maxHops = 8

    /// Regular files: path relative to the repository root → blob SHA.
    let files: [String: String]
    /// Links: path relative to the repository root → the link text (its target).
    let links: [String: String]
    /// Every directory that holds a file or a link, relative to the repository root.
    private let directories: Set<String>

    /// A resolver over a tree's regular files and links.
    init(files: [String: String], links: [String: String]) {
        self.files = files
        self.links = links
        var parents: Set<String> = []
        for path in Array(files.keys) + Array(links.keys) {
            var components = path.split(separator: "/", omittingEmptySubsequences: true)
            components.removeLast()
            while !components.isEmpty, parents.insert(components.joined(separator: "/")).inserted {
                components.removeLast()
            }
        }
        directories = parents
    }

    /// The blob SHA that `path` reads as, following links; `nil` when it does not resolve to a
    /// regular file.
    func resolve(_ path: String) -> String? {
        canonicalPath(path).flatMap { files[$0] }
    }

    /// D20: what `path` (a link) contributes: the link itself when it resolves to a file, or
    /// every file under the directory it resolves to, keyed by their path under the link,
    /// nested links followed the same way. A link to its own directory or an ancestor of it is
    /// ``Expansion/enclosingDirectory``; nested inside an expansion, such a link, a directory
    /// already being expanded further up (a cycle), and nesting deeper than ``maxHops`` all
    /// contribute nothing.
    func expand(_ path: String) -> Expansion {
        expand(path, expanding: [])
    }

    private func expand(_ path: String, expanding: [String]) -> Expansion {
        guard let canonical = canonicalPath(path) else { return .unresolved }
        if let sha = files[canonical] {
            return .files([path: sha])
        }
        guard canonical.isEmpty || directories.contains(canonical) else { return .unresolved }
        if encloses(canonical, linkAt: path) { return .enclosingDirectory }
        guard !expanding.contains(canonical), expanding.count < Self.maxHops else { return .files([:]) }
        var result: [String: String] = [:]
        let prefix = canonical + "/"
        for (file, sha) in files where file.hasPrefix(prefix) {
            result[path + "/" + file.dropFirst(prefix.count)] = sha
        }
        for link in links.keys.sorted() where link.hasPrefix(prefix) {
            let nested = path + "/" + link.dropFirst(prefix.count)
            guard case let .files(contributed) = expand(nested, expanding: expanding + [canonical]) else { continue }
            result.merge(contributed) { existing, _ in existing }
        }
        return .files(result)
    }

    /// Whether `directory` (canonical; empty for the repository root) is the directory that
    /// holds the link at `path`, or an ancestor of it. The link's own location is taken with
    /// its parent's links followed, so a link reached through a directory link is judged where
    /// it really is.
    private func encloses(_ directory: String, linkAt path: String) -> Bool {
        directory.isEmpty || location(of: path)?.hasPrefix(directory + "/") ?? false
    }

    /// Where the entry at `path` is: its parent directory with every link followed, then its own name, not
    /// followed. `nil` when the parent does not resolve.
    func location(of path: String) -> String? {
        var components = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard let name = components.popLast(),
              let parent = canonicalPath(components.joined(separator: "/")) else { return nil }
        return parent.isEmpty ? name : parent + "/" + name
    }

    /// `path` with every link in it followed, as a path of the tree without links; `nil` when
    /// a link is absolute, leaves the tree, is missing its text, or more than ``maxHops``
    /// links are needed.
    private func canonicalPath(_ path: String) -> String? {
        var components = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        var hops = 0
        while true {
            guard let linkIndex = firstLinkPrefix(of: components) else {
                return components.joined(separator: "/")
            }
            hops += 1
            let linkPath = components[0...linkIndex].joined(separator: "/")
            guard hops <= Self.maxHops,
                  let target = links[linkPath],
                  !target.isEmpty,
                  !target.hasPrefix("/"),
                  let resolved = Self.normalised(
                      Array(components[..<linkIndex]) + target.split(separator: "/").map(String.init)
                  ) else {
                return nil
            }
            components = resolved + components[(linkIndex + 1)...]
        }
    }

    /// The index of the last component of the shortest prefix of `components` that is a link.
    private func firstLinkPrefix(of components: [String]) -> Int? {
        var prefix = ""
        for (index, component) in components.enumerated() {
            prefix = prefix.isEmpty ? component : prefix + "/" + component
            if links[prefix] != nil { return index }
        }
        return nil
    }

    /// `components` with `.` dropped and `..` applied; `nil` when `..` would leave the tree.
    static func normalised(_ components: [String]) -> [String]? {
        var result: [String] = []
        for component in components where !component.isEmpty && component != "." {
            if component == ".." {
                guard result.popLast() != nil else { return nil }
            } else {
                result.append(component)
            }
        }
        return result
    }
}
