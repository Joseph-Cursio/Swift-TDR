import Foundation

/// The commands that talk to a clone's remote: full clones (never partial or blobless, so the
/// screen reads every object offline), fetches, pull-request heads and submodules.
extension CorpusGit {
    /// A full clone of `url` into `path`, with a checkout (submodules are initialised from it);
    /// `checkout: false` for a submodule repository written beside an unrelated checkout. git runs in
    /// `directory` (no `-C` when nil), which a relative `url` or `path` would resolve against.
    func clone(_ url: String, to path: String, checkout: Bool = true, in directory: String? = nil) throws {
        let options = checkout ? ["--quiet"] : ["--quiet", "--no-checkout"]
        _ = try checked(["clone"] + options + ["--", url, path], in: directory)
    }

    /// Fetches every branch and tag of `origin`.
    func fetchOrigin(in root: String) throws {
        _ = try checked(["fetch", "--quiet", "--force", "--tags", "origin"], in: root)
    }

    /// Fetches `refs/pull/<number>/head` into `refs/corpus/pull/<number>`; whether it was fetched.
    func fetchPullHead(_ number: Int, in root: String) -> Bool {
        succeeds(["fetch", "--quiet", "origin", "+refs/pull/\(number)/head:\(Self.pullRef(number))"], in: root)
    }

    /// The local ref a pull request's head is fetched into.
    static func pullRef(_ number: Int) -> String {
        "refs/corpus/pull/\(number)"
    }

    /// Makes `commit` present: fetched by name from `origin`, else with every branch and tag.
    /// Whether the clone has it afterwards.
    func fetchCommit(_ commit: String, in root: String) -> Bool {
        if commitExists(commit, in: root) {
            return true
        }
        guard !commit.hasPrefix("-") else {
            return false
        }
        if succeeds(["fetch", "--quiet", "origin", commit], in: root), commitExists(commit, in: root) {
            return true
        }
        try? fetchOrigin(in: root)
        return commitExists(commit, in: root)
    }

    /// `remote.origin.url`, or nil.
    func originURL(in root: String) -> String? {
        try? lines(["config", "--get", "remote.origin.url"], in: root).first
    }

    /// `git submodule update --init -- <path>`: initialises the submodule the checkout records at
    /// `path`; whether git succeeded.
    @discardableResult
    func initSubmodule(_ path: String, in root: String) -> Bool {
        succeeds(["submodule", "update", "--init", "--quiet", "--", path], in: root)
    }

    /// The URL `.gitmodules` at `commit` gives the submodule at `path`, as written there.
    func submoduleURL(_ path: String, at commit: String, in root: String) -> String? {
        let blob = ["config", "--blob", "\(commit):.gitmodules"]
        guard let entries = try? lines(blob + ["--get-regexp", #"^submodule\..*\.path$"#], in: root) else {
            return nil
        }
        for entry in entries {
            guard let space = entry.firstIndex(of: " "), entry[entry.index(after: space)...] == path else {
                continue
            }
            let key = entry[..<space]
            guard key.hasPrefix("submodule."), key.hasSuffix(".path") else {
                continue
            }
            let name = key.dropFirst("submodule.".count).dropLast(".path".count)
            return try? lines(blob + ["--get", "submodule.\(name).url"], in: root).first
        }
        return nil
    }
}
