import Foundation
@testable import TDReviewCore
@testable import TDReviewSwiftProfile

/// E124: `Probes/OwnTestingProbe`, whose OwnTests target is built with a swift-testing release of its own, and what
/// `run.sh` captured of its runs.
enum OwnTestingCaptures {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Probes/OwnTestingProbe", isDirectory: true)

    /// The finished process of the capture `name`, or one with the file and console given instead.
    static func invocation(_ name: String, in directory: String) throws -> Invocation {
        let captures = root.appendingPathComponent("Captures/swift-6.4.4")
        return try invocation(
            stream: String(contentsOf: captures.appendingPathComponent("\(name).jsonl"), encoding: .utf8),
            console: String(contentsOf: captures.appendingPathComponent("\(name).console.txt"), encoding: .utf8),
            exit: 1, in: directory
        )
    }

    /// A process that wrote `stream` (`nil`: no file) and `console` and ended with `exit`.
    static func invocation(
        stream: String?, console: String, exit: Int32, in directory: String, timedOut: Bool = false
    ) throws -> Invocation {
        let (channel, log) = (FilePath.join(directory, "events.jsonl"), FilePath.join(directory, "console.txt"))
        try? FileManager.default.removeItem(atPath: channel)
        try stream?.write(toFile: channel, atomically: true, encoding: .utf8)
        try console.write(toFile: log, atomically: true, encoding: .utf8)
        let outcome = ProcessOutcome(termination: .exited(exit), timedOut: timedOut, logPath: log)
        return Invocation(outcome: outcome, channelFile: channel, logPath: log)
    }

    /// The capture `name` without the lines `isLost` picks, as a process that died earlier leaves it.
    static func cut(
        _ name: String, exit: Int32, timedOut: Bool, in directory: String, isLost: (Line) -> Bool
    ) throws -> Invocation {
        let whole = try invocation(name, in: directory)
        let lines = try String(contentsOfFile: whole.channelFile, encoding: .utf8).split(separator: "\n").map(Line.init)
        let kept = lines.filter { !isLost($0) }.map(\.text)
        let console = try String(contentsOfFile: whole.logPath, encoding: .utf8)
        return try invocation(
            stream: kept.joined(separator: "\n") + "\n", console: console, exit: exit, in: directory, timedOut: timedOut
        )
    }

    /// One line of a captured stream.
    struct Line {
        var text: Substring
        var isOwn: Bool { text.hasSuffix("\"version\":0}") }
        var isPlain: Bool { text.contains("PlainTests") }

        func has(_ kinds: String...) -> Bool { kinds.contains { text.contains("\"kind\":\"\($0)\"") } }
    }

    /// The probe as an arm's tree, with only the test targets named. The runner's own processes fail at once, since
    /// their package directory does not exist, so a rerun shows in its timing and as a CRASH cell.
    static func runner(targets: [String], in directory: String) throws -> SwiftArmRunner {
        let sources = try targets.sorted().map { target in
            let path = "Tests/\(target)/\(target).swift"
            return SourceFile(
                path: path, contents: try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            )
        }
        let manifest = try String(contentsOf: root.appendingPathComponent("Package.swift"), encoding: .utf8)
        let paths = ["Package.swift", "Sources/Lib/Lib.swift"] + sources.map(\.path)
        let side = SwiftRevisionAnalysis.Side(
            snapshot: SwiftTestInventory.snapshot(of: sources), sources: sources,
            package: SwiftPackageSide(
                layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths), manifest: manifest,
                manifestName: "Package.swift", paths: paths
            )
        )
        return SwiftArmRunner(
            arm: .r11, packageRoot: FilePath.join(directory, "missing-package"), side: side,
            workDirectory: directory, settings: ArmSettings(scratchRoot: directory), streamVersion: "6.4",
            toolchainLine: "Apple Swift version 6.4.4"
        )
    }

    static func withDirectory<T>(_ body: (String) throws -> T) throws -> T {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-own-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        return try body(url.path)
    }
}
