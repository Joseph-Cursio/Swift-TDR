import Foundation
import RevidCore
import SwiftParser
import SwiftSyntax

/// The Swift profile's static `inventory(tree)` operation (§11.1, ID-1).
public enum SwiftTestInventory {
    /// Tests declared in one source file, before collision handling.
    public static func entries(inSource source: String, file: String, module: String) -> [InventoryEntry] {
        let tree = Parser.parse(source: source)
        let visitor = TestDeclarationVisitor(module: module, file: file, tree: tree)
        visitor.walk(tree)
        return visitor.entries
    }

    /// Tests in a SwiftPM package that uses the conventional layout:
    /// each directory under `Tests/` is a test target whose module has its name.
    ///
    /// Targets with a custom `path:` need the manifest (`swift package describe`,
    /// SW-9), which executes `Package.swift` and so is an untrusted step (NFR-8).
    /// That mapping is not built yet.
    public static func entries(inPackageAt root: URL) throws -> [InventoryEntry] {
        let fileManager = FileManager.default
        let testsRoot = root.appendingPathComponent("Tests", isDirectory: true)
        let targets = try fileManager.contentsOfDirectory(
            at: testsRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var entries: [InventoryEntry] = []
        for target in targets {
            for file in try swiftFiles(under: target) {
                let source = try String(contentsOf: file, encoding: .utf8)
                let relative = relativePath(of: file, from: root)
                entries += Self.entries(inSource: source, file: relative, module: target.lastPathComponent)
            }
        }
        return IdentityResolver.resolveCollisions(entries)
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

    private static func relativePath(of file: URL, from root: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let filePath = file.standardizedFileURL.path
        guard filePath.hasPrefix(rootPath) else { return filePath }
        return String(filePath.dropFirst(rootPath.count).drop { $0 == "/" })
    }
}
