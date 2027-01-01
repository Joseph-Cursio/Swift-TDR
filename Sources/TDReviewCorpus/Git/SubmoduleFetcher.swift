import Foundation

/// E13: TD-Review's workspace writes a submodule from the checkout's own repository at
/// `<root>/<path>`, and only when that repository has the recorded commit; otherwise the
/// submodule is left empty and a failed build reads as infrastructure. So `corpus fetch` makes
/// every gitlink of the commits a pull request's pairs use present there: the submodule is
/// initialised (`git submodule update --init`), or cloned from the URL `.gitmodules` records at that
/// commit when the checkout does not record it, then each recorded commit is fetched into it, and
/// the same is done inside it, to a fixed depth.
///
/// The checkout is third-party content, so a gitlink path is followed only when no component of
/// `<root>/<path>` (its `.git` marker included) is a symbolic link and the path stays under the root;
/// otherwise its commits are reported missing and no git command runs there. The fallback clone takes
/// only an absolute URL whose scheme the transport policy allows (``CorpusGit/allowedSchemes``).
struct SubmoduleFetcher: Sendable {
    /// How deep nested submodules are followed.
    static let maximumDepth = 3

    let git: CorpusGit

    /// Makes the gitlinks of `commits` present under `root`; returns the ones still missing and the ones
    /// whose fetch got no answer (paths relative to the outermost repository, prefixed by `prefix`).
    func fetch(commits: [String], in root: String, prefix: String = "", depth: Int = 0) -> FetchedSubmodules {
        var recorded: [String: Set<String>] = [:]
        var recordedAt: [String: String] = [:]
        for commit in Set(commits).sorted() {
            for (path, sha) in (try? git.gitlinks(at: commit, in: root)) ?? [:] {
                recorded[path, default: []].insert(sha)
                recordedAt[path] = recordedAt[path] ?? commit
            }
        }
        var fetched = FetchedSubmodules()
        for path in recorded.keys.sorted() {
            let shas = (recorded[path] ?? []).sorted()
            let repository = root + "/" + path
            let available = ensureRepository(path, in: root, recordedAt: recordedAt[path])
            guard available == .present else {
                fetched.record(shas.map { "\(prefix)\(path)@\($0)" }, available)
                continue
            }
            var present: [String] = []
            for sha in shas {
                let outcome = git.fetchCommit(sha, in: repository)
                fetched.record(["\(prefix)\(path)@\(sha)"], outcome)
                if outcome == .present {
                    present.append(sha)
                }
            }
            if depth + 1 < Self.maximumDepth, !present.isEmpty {
                fetched.merge(
                    fetch(commits: present, in: repository, prefix: "\(prefix)\(path)/", depth: depth + 1)
                )
            }
        }
        return fetched
    }

    /// Whether `<root>/<path>` holds a repository, initialising or cloning it first if needed; `absent`
    /// without touching it when the path leaves the root or runs through a symbolic link.
    private func ensureRepository(_ path: String, in root: String, recordedAt commit: String?) -> FetchOutcome {
        let repository = root + "/" + path
        let marker = repository + "/.git"
        guard Self.staysInside(path, root: root) else {
            return .absent
        }
        if FileManager.default.fileExists(atPath: marker) {
            return Self.staysInside(path + "/.git", root: root) ? .present : .absent
        }
        let initialised = git.initSubmodule(path, in: root)
        guard Self.staysInside(path, root: root) else {
            return .absent
        }
        if FileManager.default.fileExists(atPath: marker) {
            return Self.staysInside(path + "/.git", root: root) ? .present : .absent
        }
        let unavailable = initialised == .present ? .absent : initialised
        guard let commit, let written = git.submoduleURL(path, at: commit, in: root),
              let url = Self.resolve(written, against: git.originURL(in: root)),
              Self.isFetchable(url, schemes: git.allowedSchemes) else {
            return unavailable
        }
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: repository)) ?? []
        guard contents.isEmpty else {
            return unavailable
        }
        let cloned = git.cloneSubmodule(url, to: repository, in: root)
        if FileManager.default.fileExists(atPath: marker) {
            return Self.staysInside(path + "/.git", root: root) ? .present : .absent
        }
        // A repository that is gone at the recorded URL does not answer for the one the checkout names.
        return cloned == .present || cloned == .absent ? unavailable : cloned
    }

    /// Whether `path` (relative to `root`) names a place under `root` reached without a symbolic link:
    /// not absolute, no `.` or `..` component, no existing prefix (`Vendor`, `Vendor/X`, ...) that is a
    /// link (read with `lstat`, never followed; a missing one is fine, git creates it). With no `..`
    /// and no link among its components, the path cannot leave the root.
    static func staysInside(_ path: String, root: String) -> Bool {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.hasPrefix("/"), !components.isEmpty,
              !components.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else {
            return false
        }
        var prefix = root
        for component in components {
            prefix += "/" + component
            let type = (try? FileManager.default.attributesOfItem(atPath: prefix))?[.type] as? FileAttributeType
            if type == .typeSymbolicLink {
                return false
            }
        }
        return true
    }

    /// Whether `url` is an absolute `scheme://` URL whose scheme is in `schemes`, so a bare path, an
    /// scp-style address, `ext::` or another `<helper>::` URL is never handed to git.
    static func isFetchable(_ url: String, schemes: Set<String>) -> Bool {
        guard let separator = url.range(of: "://") else {
            return false
        }
        let scheme = url[..<separator.lowerBound].lowercased()
        return !scheme.isEmpty && scheme.allSatisfy { $0.isLetter || $0.isNumber || "+-.".contains($0) }
            && schemes.contains(scheme)
    }

    /// A submodule URL as git resolves it: a relative one (`./`, `../`) against the superproject's
    /// origin, one directory up per `../`; nil when it is relative and there is no origin, or it
    /// climbs above the origin's host.
    static func resolve(_ url: String, against origin: String?) -> String? {
        guard url.hasPrefix("./") || url.hasPrefix("../") else {
            return url
        }
        guard let origin else {
            return nil
        }
        var base = origin
        while base.hasSuffix("/") {
            base.removeLast()
        }
        var rest = Substring(url)
        while true {
            if rest.hasPrefix("./") {
                rest = rest.dropFirst(2)
            } else if rest.hasPrefix("../") {
                guard let slash = base.lastIndex(of: "/"), !base[..<slash].hasSuffix("/") else {
                    return nil
                }
                base = String(base[..<slash])
                rest = rest.dropFirst(3)
            } else {
                break
            }
        }
        return rest.isEmpty ? base : base + "/" + rest
    }
}
