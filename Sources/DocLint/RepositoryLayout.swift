import Foundation

/// Where the definitions live and which files are linted.
///
/// Linted: the PRD and every other top-level `docs/*.md` (including the generated
/// `docs/rules.md`, which must resolve like any other page), `CLAUDE.md`, `README.md`, the root
/// `Package.swift`, every `.swift` file under `Sources`, `Specs`, `Tests`, `Probes` and `docs` (the
/// conformance fixture's sources), every `.md` and `.sh` file under `Probes`, and every `.md` and
/// `.feature` file under `Specs`. Committed
/// captures, goldens (`docs/conformance/*.md` / `.txt`) and JSON are generated output and are never
/// read. Hidden directories and `.build` are skipped.
public enum RepositoryLayout {
    /// The PRD: requirement and section definitions.
    public static let specification = "docs/TDR PRD v1.0.md"
    /// The classification decisions (`D<n>`).
    public static let classificationDecisions = "docs/classification-decisions.md"
    /// The execution decisions (`E<n>`).
    public static let executionDecisions = "docs/execution-decisions.md"
    /// Appendix A's M1-variant terminal report, which `GoldenQuoteLinter` reads quoted acceptance strings against.
    public static let m1Golden = "docs/conformance/ledger-pr42-m1.txt"

    /// Every linted file under `root`, sorted by path (NFR-1).
    public static func files(under root: URL) -> [LintedFile] {
        let manager = FileManager.default
        var files: [LintedFile] = []
        let docs = (try? manager.contentsOfDirectory(atPath: root.appendingPathComponent("docs").path)) ?? []
        for name in docs where name.hasSuffix(".md") {
            files.append(LintedFile(path: "docs/" + name, role: role(ofDocument: "docs/" + name)))
        }
        let guides = ["CLAUDE.md", "README.md"]
        for name in guides where manager.fileExists(atPath: root.appendingPathComponent(name).path) {
            files.append(LintedFile(path: name, role: .projectGuide))
        }
        if manager.fileExists(atPath: root.appendingPathComponent("Package.swift").path) {
            files.append(LintedFile(path: "Package.swift", role: .swiftSource))
        }
        for directory in ["Sources", "Specs", "Tests", "Probes", "Scripts", "docs"] {
            for path in walk(root, directory) {
                if let role = role(ofWalked: path, under: directory) {
                    files.append(LintedFile(path: path, role: role))
                }
            }
        }
        return files.sorted { $0.path < $1.path }
    }

    /// The role of a file found by the walk, or nil when it is not linted.
    static func role(ofWalked path: String, under directory: String) -> FileRole? {
        if path.hasSuffix(".swift") { return .swiftSource }
        switch directory {
        case "Probes" where path.hasSuffix(".md"), "Specs" where path.hasSuffix(".md"): return .projectGuide
        case "Probes" where path.hasSuffix(".sh"), "Scripts": return .shellScript
        case "Specs" where path.hasSuffix(".feature"): return .feature
        default: return nil
        }
    }

    private static func role(ofDocument path: String) -> FileRole {
        switch path {
        case specification: .specification
        case classificationDecisions, executionDecisions: .decisionRecord
        default: .document
        }
    }

    /// Regular files under `root/directory`, as root-relative paths, skipping hidden
    /// directories and `.build`.
    private static func walk(_ root: URL, _ directory: String) -> [String] {
        let base = root.appendingPathComponent(directory)
        guard let enumerator = FileManager.default.enumerator(
            at: base,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        let basePath = base.resolvingSymlinksInPath().path
        var paths: [String] = []
        for case let url as URL in enumerator {
            if url.lastPathComponent == ".build" {
                enumerator.skipDescendants()
                continue
            }
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            let full = url.resolvingSymlinksInPath().path
            guard full.hasPrefix(basePath + "/") else { continue }
            paths.append(directory + "/" + full.dropFirst(basePath.count + 1))
        }
        return paths
    }
}
