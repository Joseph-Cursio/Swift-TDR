import Foundation
import RevidCore
import SwiftParser
import SwiftSyntax

/// The Swift profile's static `inventory(tree)` operation (§11.1, ID-1).
public enum SwiftTestInventory {
    /// Tests declared in one source file, before collision handling. The file is read as a
    /// whole test target of its own, so its declarations see each other (suite markers on
    /// extensions, XCTest subclasses and extensions: D4, D21); declaration order, then
    /// inherited XCTest identities (SW-7).
    public static func entries(inSource source: String, file: String, module: String) -> [InventoryEntry] {
        ModuleInventory(module: module, files: [(file, Parser.parse(source: source))]).entries
    }

    /// Tests in a SwiftPM package that uses the conventional layout:
    /// each directory under `Tests/` is a test target whose module has its name.
    ///
    /// Targets with a custom `path:` need the manifest (`swift package describe`,
    /// SW-9), which executes `Package.swift` and so is an untrusted step (NFR-8).
    /// That mapping is not built yet.
    public static func entries(inPackageAt root: URL) throws -> [InventoryEntry] {
        try snapshot(ofPackageAt: root).entries
    }

    /// The full inventory (``snapshot(of:)``) of the Swift files under `Tests/<Target>/`
    /// in a package checkout.
    public static func snapshot(ofPackageAt root: URL) throws -> InventorySnapshot {
        let fileManager = FileManager.default
        let testsRoot = root.appendingPathComponent("Tests", isDirectory: true)
        let targets = try fileManager.contentsOfDirectory(
            at: testsRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var files: [SourceFile] = []
        for target in targets {
            for file in try swiftFiles(under: target) {
                let source = try String(contentsOf: file, encoding: .utf8)
                files.append(SourceFile(path: relativePath(of: file, from: root), contents: source))
            }
        }
        return snapshot(of: files)
    }

    private static func swiftFiles(under directory: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return enumerator
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
            .sorted { $0.path < $1.path }
    }

    /// The path of `file` below `root`. Symlinks are resolved when the plain paths
    /// disagree (`/var` versus `/private/var`), so the result always starts `Tests/`.
    private static func relativePath(of file: URL, from root: URL) -> String {
        let candidates = [
            (root.standardizedFileURL.path, file.standardizedFileURL.path),
            (root.resolvingSymlinksInPath().path, file.resolvingSymlinksInPath().path),
        ]
        for (rootPath, filePath) in candidates where filePath.hasPrefix(rootPath + "/") {
            return String(filePath.dropFirst(rootPath.count).drop { $0 == "/" })
        }
        return file.standardizedFileURL.path
    }
}
