import TDReviewCore
import TDReviewSwiftProfile

/// CF-1, CF-3 (E57, E58): the configuration a command runs with: the base commit's
/// `.td-review.yml` (or `--config`'s file), under the command line's values, over the profile's
/// defaults.
enum RunConfiguration {
    /// `--config`'s help, shared by every command that reads the file.
    static let configHelp = "A .td-review.yml to use instead of the base commit's (E57)."

    /// The resolved configuration, and the file as loaded: its warnings, and what the pull request does to its
    /// known-flaky list (E128).
    ///
    /// - Throws: ``ConfigError`` for a file TD-Review cannot use (exit 2); ``GitError``.
    static func resolve(
        repository: GitRepository,
        selection: RevisionSelection,
        packagePrefix: String,
        explicitPath: String?,
        commandLine: ResolvedConfig.CommandLine
    ) throws -> (config: ResolvedConfig, loaded: ConfigLoader.Loaded) {
        let loaded = try ConfigLoader.load(
            repository: repository, base: selection.base, head: selection.head, packagePrefix: packagePrefix,
            explicitPath: explicitPath
        )
        try SwiftDeterminismControls.checkConfigured(loaded.config, origin: loaded.file.label)
        let resolved = ResolvedConfig(commandLine: commandLine, config: loaded.config, file: loaded.file)
        return (resolved, loaded)
    }
}
