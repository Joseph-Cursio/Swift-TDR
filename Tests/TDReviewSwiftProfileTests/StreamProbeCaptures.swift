import Foundation
import TDReviewCore
import TDReviewSwiftProfile

/// The M0 probe package (`Probes/StreamProbe`) and the streams `run.sh` captured from it.
enum StreamProbeCaptures {
    /// Where `run.sh` copied the package before running it: the root the captures name.
    static let capturedRoot = "/private/tmp/revid-stream-probe"
    static let macOS = "swift-6.4"
    /// SW-26: `run-linux.sh`'s captures, from the official Swift image.
    static let linux = "swift-6.4.4-linux"

    static let probeRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Probes/StreamProbe", isDirectory: true)

    static func data(_ name: String, in captures: String = macOS) throws -> Data {
        try Data(contentsOf: probeRoot.appendingPathComponent("Captures/\(captures)/\(name)"))
    }

    static func text(_ name: String, in captures: String = macOS) throws -> String {
        String(bytes: try data(name, in: captures), encoding: .utf8) ?? ""
    }

    /// The probe package's inventory and setup code, as an arm's would be (NO-3).
    static func locator() throws -> FailureSiteLocator {
        try locator(inPackageAt: probeRoot)
    }

    static func locator(inPackageAt root: URL) throws -> FailureSiteLocator {
        let entries = try SwiftTestInventory.entries(inPackageAt: root)
        let testsRoot = root.appendingPathComponent("Tests")
        let files = FileManager.default.enumerator(at: testsRoot, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" } ?? []
        let sources = try files.map { url in
            SourceFile(
                path: "Tests/" + url.path.dropFirst(testsRoot.path.count + 1),
                contents: try String(contentsOf: url, encoding: .utf8)
            )
        }
        return FailureSiteLocator(entries: entries, sources: sources)
    }

    static func readStream(
        _ name: String, version: String = "6.4", in captures: String = macOS
    ) throws -> RunReading {
        let reader = try SwiftTestingStreamReader(version: version, packageRoot: capturedRoot, locator: locator())
        return try reader.read(data("\(name).jsonl", in: captures))
    }

    static func readXCTest(_ name: String, in captures: String = macOS) throws -> RunReading {
        let reader = XCTestResultReader(
            packageRoot: capturedRoot, locator: try locator(), dialect: captures == linux ? .corelibs : .darwin
        )
        return try reader.read(
            xunit: data("\(name).xml", in: captures), console: text("\(name).console.txt", in: captures)
        )
    }
}
