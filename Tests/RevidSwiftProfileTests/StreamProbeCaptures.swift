import Foundation
import RevidCore
import RevidSwiftProfile

/// The M0 probe package (`Probes/StreamProbe`) and the streams `run.sh` captured from it.
enum StreamProbeCaptures {
    /// Where `run.sh` copied the package before running it: the root the captures name.
    static let capturedRoot = "/private/tmp/revid-stream-probe"
    static let toolchain = "6.4"

    static let probeRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Probes/StreamProbe", isDirectory: true)

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: probeRoot.appendingPathComponent("Captures/swift-\(toolchain)/\(name)"))
    }

    static func text(_ name: String) throws -> String {
        String(bytes: try data(name), encoding: .utf8) ?? ""
    }

    /// The probe package's inventory and setup code, as an arm's would be (NO-3).
    static func locator() throws -> FailureSiteLocator {
        let entries = try SwiftTestInventory.entries(inPackageAt: probeRoot)
        let testsRoot = probeRoot.appendingPathComponent("Tests")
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

    static func readStream(_ name: String, version: String = "6.4") throws -> RunReading {
        let reader = try SwiftTestingStreamReader(version: version, packageRoot: capturedRoot, locator: locator())
        return try reader.read(data("\(name).jsonl"))
    }

    static func readXCTest(_ name: String) throws -> RunReading {
        let reader = XCTestResultReader(packageRoot: capturedRoot, locator: try locator())
        return try reader.read(xunit: data("\(name).xml"), console: text("\(name).console.txt"))
    }
}
