import Foundation
import TDReviewCore

/// The files of a package directory on disk as a ``TreeListing``, so that the layout and the names of linked files
/// (D20) are worked out as they are for a commit. A listing's blob "SHA" is the path to read the file at.
///
/// Hidden entries are left out, as SwiftPM leaves them out of a target; a hidden folder on the way to a target's
/// `path:` is entered. Links are followed as D20 has it, except that one may lead out of the package, as SwiftPM
/// lets it.
struct CheckoutWalk {
    /// The files found so far, and the links that are not followed.
    private(set) var tree = TreeListing(blobs: [:])
    /// The package-relative directories found, links to one included.
    private(set) var directories: Set<String> = []
    /// The directories that could not be listed, with the reason.
    private(set) var unreadable: [String: any Error] = [:]

    private let root: String
    private let wanted: [String]

    /// Lists the package at `root`: its own entries, and everything in the directories that hold one of `wanted`
    /// (normalised, package-relative; `""` for the whole package) or lie in it.
    ///
    /// - Throws: When `root` itself can't be listed.
    init(root: URL, wanted: [String]) throws {
        self.root = root.resolvingSymlinksInPath().path
        self.wanted = wanted
        walk("", at: self.root, expanding: [])
        if let error = unreadable[""] {
            throw error
        }
        tree.unresolvedSymlinks.sort()
        tree.enclosingSymlinks.sort()
    }

    /// Whether the directory at `path`, named `name`, can hold a target's file.
    private func isWanted(_ path: String, named name: String) -> Bool {
        wanted.contains { root in
            SwiftPackageLayout.isPath(root, under: path)
                || (!name.hasPrefix(".") && (root == path || SwiftPackageLayout.isPath(path, under: root)))
        }
    }

    /// Adds what the directory `real` holds under the package-relative `path`. `expanding` are the directories whose
    /// links led here.
    private mutating func walk(_ path: String, at real: String, expanding: [String]) {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: real)
        } catch {
            unreadable[path] = error
            return
        }
        for name in names.sorted() {
            let entry = path.isEmpty ? name : "\(path)/\(name)"
            guard !name.hasPrefix(".") || isWanted(entry, named: name) else { continue }
            let location = "\(real)/\(name)"
            switch Self.kind(of: location) {
            case S_IFDIR:
                directories.insert(entry)
                if isWanted(entry, named: name) {
                    walk(entry, at: location, expanding: expanding)
                }

            case S_IFLNK:
                follow(entry, named: name, at: location, in: real, expanding: expanding)

            case S_IFREG:
                add(entry, at: location, isLinked: !expanding.isEmpty)

            default:
                break
            }
        }
    }

    /// D20: a link to a file is a file of its own; a link to a directory holds its files, unless the link is inside it.
    private mutating func follow(
        _ entry: String, named name: String, at location: String, in real: String, expanding: [String]
    ) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: location, isDirectory: &isDirectory) else {
            tree.unresolvedSymlinks.append(entry)
            return
        }
        guard isDirectory.boolValue else {
            add(entry, at: location, isLinked: !expanding.isEmpty)
            return
        }
        let target = URL(fileURLWithPath: location).resolvingSymlinksInPath().path
        guard target != "/", real != target, !real.hasPrefix(target + "/") else {
            tree.enclosingSymlinks.append(entry)
            return
        }
        directories.insert(entry)
        if isWanted(entry, named: name), !expanding.contains(target), expanding.count < Self.maxNesting {
            walk(entry, at: target, expanding: expanding + [target])
        }
    }

    private mutating func add(_ entry: String, at location: String, isLinked: Bool) {
        tree.blobs[entry] = location
        if isLinked {
            let isInside = location.hasPrefix(root + "/")
            tree.linkedPaths[entry] = isInside ? String(location.dropFirst(root.count + 1)) : location
        }
    }

    /// The file type bits of the entry at `path`, a link not followed; `nil` when it is gone. (`FileManager`'s
    /// attributes read far more, which shows in a folder with tens of thousands of files.)
    private static func kind(of path: String) -> mode_t? {
        var information = stat()
        return lstat(path, &information) == 0 ? information.st_mode & S_IFMT : nil
    }

    /// D20: the deepest nesting of directory links followed inside one another.
    private static let maxNesting = 8
}
