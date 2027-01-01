import Foundation

/// NFR-13 (E116): what `swift build` and `swift package resolve` get of TD-Review's own environment.
///
/// A build runs the pull request's manifest, plugins and macros, so an access token in the developer's
/// shell would reach them. Only what a build is known to need goes through, by name.
public enum SwiftBuildEnvironment {
    /// What finds the toolchain, as for a test process, and what the test process has of its own
    /// instead: the developer's home (SwiftPM's caches, git's settings) and temporary directory.
    static let toolchain = SwiftDeterminismControls.passedThrough + ["HOME", "TMPDIR"]
    /// Where the compiler, the linker and `pkg-config` look for system libraries, and where tools
    /// keep caches and settings. Each names a path or a program.
    static let paths = [
        "CC", "CXX", "CPATH", "C_INCLUDE_PATH", "CPLUS_INCLUDE_PATH", "LIBRARY_PATH", "LD_LIBRARY_PATH",
        "PKG_CONFIG_PATH", "PKG_CONFIG_LIBDIR", "XDG_CACHE_HOME", "XDG_CONFIG_HOME",
    ]
    /// How SwiftPM and git reach a dependency's host: paths, addresses and switches. Two lead to
    /// credentials and hold none: the SSH agent's socket, for a private dependency over SSH, and the
    /// session bus of a Linux desktop's keyring. Git's numbered `GIT_CONFIG_*` often hold tokens and stay out.
    static let network = [
        "SSH_AUTH_SOCK", "DBUS_SESSION_BUS_ADDRESS", "XDG_RUNTIME_DIR",
        "GIT_SSH", "GIT_SSH_COMMAND", "GIT_SSH_VARIANT", "GIT_LFS_SKIP_SMUDGE",
        "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM",
        "GIT_SSL_CAINFO", "GIT_SSL_CAPATH", "GIT_SSL_CERT", "GIT_SSL_KEY", "GIT_PROXY_SSL_CAINFO",
        "SSL_CERT_FILE", "SSL_CERT_DIR", "NO_PROXY", "no_proxy",
        "ALL_PROXY", "HTTPS_PROXY", "HTTP_PROXY", "all_proxy", "http_proxy", "https_proxy",
    ]
    static let language = ["LANG", "LC_ALL", "LC_CTYPE"]

    static let passedThrough = toolchain + paths + network + language

    /// Where SwiftPM and git take a login from, when a user sets them: never passed unasked, and the
    /// header names the ones that are set, since a private dependency then fails.
    static let credentials = [
        "GIT_CONFIG_COUNT", "SWIFTPM_NETRC_DATA", "SWIFTPM_REGISTRY_LOGIN", "SWIFTPM_REGISTRY_PASSWORD",
        "SWIFTPM_REGISTRY_TOKEN", "SWIFTPM_SOURCE_CONTROL_TOKEN",
    ]

    /// The whole environment of one build: the listed variables `inherited` has, and those
    /// `--pass-env` names (`requested`).
    static func environment(
        requested: [String], inherited: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        let names = Set(passedThrough).subtracting(withheld(requested, inherited)).union(requested)
        var environment = inherited.filter { names.contains($0.key) }
        environment["PATH"] = environment["PATH"] ?? SwiftDeterminismControls.defaultPath
        return environment
    }

    /// What every test process gets beside TD-Review's own variables: the ones `.td-review.yml` pins and the
    /// ones `--pass-env` names, which win over the file. `swift test` reads the manifest again, so a
    /// variable the manifest needs must reach it too.
    static func testVariables(
        pinned: [String: String],
        requested: [String],
        inherited: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        pinned.merging(inherited.filter { requested.contains($0.key) }) { _, passed in passed }
    }

    /// The header's lines: what the code under test sees, and each listed or credential variable it
    /// does not get. Names only, never a value.
    static func disclosures(
        requested: [String],
        pinned: [String: String] = [:],
        inherited: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String] {
        var line = "builds and dependency resolution get only the toolchain, path, network and language variables of "
            + "TD-Review's environment, and tests only the toolchain's, so code that reads another finds it unset; "
        line += requested.isEmpty
            ? "--pass-env NAME passes one"
            : "--pass-env passed " + Set(requested).sorted().joined(separator: ", ") + " to builds and tests"
        let overridden = Set(requested).filter { pinned[$0] != nil }.sorted()
        if !overridden.isEmpty {
            line += ", over the configuration's `pinned` for " + overridden.joined(separator: ", ")
        }
        return [line + " (NFR-13)"] + withheld(requested, inherited).map {
            "\($0) is set and may hold a password or token, so builds did not get it; "
                + "--pass-env \($0) passes it (NFR-13)"
        }
    }

    /// The warning beside a build that failed, which a variable TD-Review withheld may have caused.
    static func failureHint(arms: [String]) -> String? {
        guard !arms.isEmpty else {
            return nil
        }
        return "\(arms.joined(separator: ", ")) did not build, and builds do not get every variable of your shell: if "
            + "the commit builds there, pass the variable it needs with --pass-env NAME (NFR-13)"
    }

    /// What the report says of the variables a test process gets beside TD-Review's own (EX-10, EX-11): the
    /// file's values, and `<NAME>` for a passed one, whose value no report may repeat.
    static func describedVariables(pinned: [String: String], requested: [String]) -> [String: String] {
        pinned.merging(requested.map { ($0, "<\($0)>") }) { _, passed in passed }
    }

    /// `names` with the variables that only work together: git stops when `GIT_CONFIG_COUNT` is set
    /// without the numbered keys and values it counts.
    public static func completed(
        _ names: [String], inherited: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String] {
        guard names.contains("GIT_CONFIG_COUNT"), let count = inherited["GIT_CONFIG_COUNT"].flatMap(Int.init) else {
            return names
        }
        let counted = inherited.keys.filter { name in
            let number = name.wholeMatch(of: /GIT_CONFIG_(?:KEY|VALUE)_(\d+)/).flatMap { Int($0.1) }
            return number.map { $0 < count } ?? false
        }
        return names + counted.filter { !names.contains($0) }.sorted()
    }

    /// Why `--pass-env` cannot take `names`, or `nil`: a name TD-Review sets itself would not reach the
    /// tests (E61 refuses it in `.td-review.yml` too), and a name that is not set is a typo to report, not a
    /// build to run without it. That text never repeats the argument: `--pass-env $TOKEN` is an easy slip,
    /// and the shell has then put the token itself there.
    public static func problem(
        with names: [String], inherited: [String: String] = ProcessInfo.processInfo.environment
    ) -> String? {
        let reserved = SwiftDeterminismControls.reservedNames
        if let name = names.first(where: reserved.contains) {
            return "--pass-env cannot pass \(name): TD-Review sets what every test process gets for it (EX-11); "
                + "reserved: \(reserved.joined(separator: ", "))"
        }
        guard let index = names.firstIndex(where: { inherited[$0] == nil }) else {
            return nil
        }
        let which = names.count > 1 ? "argument \(index + 1) of --pass-env" : "--pass-env's argument"
        return "\(which) is not the name of a variable that is set; give the name alone, without $ or a value"
    }

    /// The values to blank in a report: SwiftPM prints a dependency's address, and a manifest may
    /// have put a token in it.
    static func redactions(
        requested: [String], inherited: [String: String] = ProcessInfo.processInfo.environment
    ) -> [Redaction] {
        Redaction.sorted(Set(requested).flatMap { name in
            inherited[name].map { Redaction.all(name: name, value: $0) } ?? []
        })
    }

    /// The set variables that builds do not get unless asked for: the credentials, a proxy whose address
    /// has a user part (`http://user:password@host`) and an SSH command that types a password.
    private static func withheld(_ requested: [String], _ inherited: [String: String]) -> [String] {
        let risky = inherited.filter { name, value in
            credentials.contains(name)
                || (name.lowercased().hasSuffix("_proxy") && passedThrough.contains(name) && value.contains("@"))
                || (name == "GIT_SSH_COMMAND" && value.contains("sshpass"))
        }
        return risky.keys.filter { !requested.contains($0) }.sorted()
    }
}
