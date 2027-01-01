/// D26 (D19): where SwiftPM roots a target that has no `path:`, as its `findPath(for:)` decides it
/// (`PackageBuilder.swift`, release/6.4.x).
///
/// The predefined directory is the first of the target's list that exists. The root is its entry with the
/// target's name when there is one. Otherwise, from tools version 5.9, it is the whole directory when the
/// target is the only one of its group in the manifest: test targets, plugins, and all others together
/// (`targetsWithCommonSourceRoot(type:)`, which counts targets with a `path:` and binary ones). SwiftPM
/// refuses any other package; such a target keeps the root `<directory>/<name>`, which holds no file.
struct PredefinedRoots {
    /// The targets SwiftPM counts together.
    private enum Group: Hashable {
        case test, plugin, other

        init(_ declaration: DeclaredTarget.Declaration) {
            switch declaration {
            case .testTarget: self = .test
            case .plugin: self = .plugin
            case .target, .executableTarget, .macro, .systemLibrary, .binaryTarget: self = .other
            }
        }
    }

    /// The first path components of the revision's files and of the entries it holds as no file.
    private let topLevel: Set<String>
    /// The first two path components of its files and of the entries it holds as no file, joined.
    private let entries: Set<String>
    /// The groups whose one target may take the whole directory.
    private let loneGroups: Set<Group>

    /// `targets` are all the manifest declares; empty when they are not all known, and then no target takes a
    /// whole directory. `paths` are the revision's package-relative files; `unlisted` its submodules and the symbolic
    /// links TD-Review does not follow (D20), which SwiftPM sees in the directory all the same.
    init(
        targets: [(name: String, declaration: DeclaredTarget.Declaration)],
        toolsVersion: ManifestToolsVersion,
        paths: [String],
        unlisted: [String] = []
    ) {
        func components(_ paths: [String]) -> [[Substring]] {
            paths.map { $0.split(separator: "/", omittingEmptySubsequences: true) }
        }
        topLevel = Set(components(paths + unlisted).compactMap { $0.first.map(String.init) })
        entries = Set(components(paths + unlisted).filter { $0.count > 1 }.map { $0.prefix(2).joined(separator: "/") })
        guard toolsVersion.isAtLeast([5, 9, 0]) else {
            loneGroups = []
            return
        }
        // Target names are unique in a manifest, so one name read twice (both branches of an `#if`) is one target.
        let names = Dictionary(grouping: targets) { Group($0.declaration) }.mapValues { Set($0.map(\.name)) }
        loneGroups = Set(names.filter { $0.value.count == 1 }.keys)
    }

    /// The root of the target `name`, which has no `path:`.
    func root(of name: String, declaration: DeclaredTarget.Declaration) -> String {
        wholeDirectory(for: name, declaration: declaration) ?? folder(of: name, declaration: declaration)
    }

    /// The place of the target's own folder, whether it exists or not.
    func folder(of name: String, declaration: DeclaredTarget.Declaration) -> String {
        "\(directory(for: declaration))/\(name)"
    }

    /// The predefined directory that the target `name` takes whole; `nil` when it has its own folder there, or may not.
    /// SwiftPM never looks for a binary target's directory.
    func wholeDirectory(for name: String, declaration: DeclaredTarget.Declaration) -> String? {
        let directory = directory(for: declaration)
        guard declaration != .binaryTarget, loneGroups.contains(Group(declaration)),
              topLevel.contains(directory), !entries.contains("\(directory)/\(name)") else {
            return nil
        }
        return directory
    }

    /// The first predefined directory that exists, else the first of the list.
    private func directory(for declaration: DeclaredTarget.Declaration) -> String {
        let directories = LayoutBuilder.predefinedDirectories(for: declaration)
        return directories.first(where: topLevel.contains) ?? directories[0]
    }
}
