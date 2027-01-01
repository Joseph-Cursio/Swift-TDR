import TDReviewCore

/// The Swift profile's `classify_paths` (IN-6) by SwiftPM convention, for callers without a
/// manifest. Paths are relative to the package root.
///
/// A thin wrapper over ``SwiftPackageLayout/conventional``; the pipeline classifies with the
/// layout read from each revision's `Package.swift` instead (D19).
public enum SwiftPathClassifier {
    /// The class of one path and, for paths under `Tests/<Target>/`, that target's module.
    ///
    /// IN-6 rules, first match wins:
    /// - `Package.swift`, `Package@swift-*.swift`, `Package.resolved` at the root: `manifest`.
    /// - `.swiftlint.yml`, `.swift-format`, `.swiftformat` (any depth), `.swiftprojectlint.yml`,
    ///   `.td-review.yml` (root) and anything under `.swiftlint/`: `provider config`.
    /// - a file under `Sources/**`, `Source/**`, `src/**`, `srcs/**` or `Plugins/**` that SwiftPM
    ///   builds or processes by its path alone (``SwiftPMFileRules``, E99): `production`; any
    ///   other file there: `other`.
    /// - `Tests/<Target>/**.swift`: `test`, module `<Target>`.
    /// - any other file under `Tests/<Target>/`: `resource/snapshot`, module `<Target>` (D10).
    /// - everything else, including a file directly in `Tests/`: `other`.
    public static func classify(_ path: String) -> (pathClass: PathClass, module: String?) {
        let classified = SwiftPackageLayout.conventional.classify(path)
        return (classified.pathClass, classified.module)
    }
}
