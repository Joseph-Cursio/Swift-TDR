import ArgumentParser
import Foundation
import TDReviewCore
import TDReviewSwiftProfile

/// `td-review inventory`: the static test inventory of one package revision (ID-1).
///
/// A development command: it shows what the Swift profile's `inventory`
/// operation sees, before any arm is built or run. It reads the files on disk, and the
/// targets from `Package.swift` as `classify` does, without running it (D19, D26).
struct InventoryCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "inventory",
        abstract: "List the tests a SwiftPM package declares, with their keys, body hashes and context hashes."
    )

    enum Format: String, ExpressibleByArgument, CaseIterable {
        case text, json
    }

    @Option(name: .long, help: "Root of the SwiftPM package.")
    var packagePath: String = "."

    @Option(name: .long, help: "Output format: \(Format.allCases.map(\.rawValue).joined(separator: ", ")).")
    var format: Format = .text

    func run() throws {
        let root = URL(fileURLWithPath: packagePath, isDirectory: true)
        let checkout: PackageCheckout
        do {
            checkout = try PackageCheckout(at: root)
        } catch {
            throw ValidationError("Could not read the tests of \(root.path): \(error.localizedDescription)")
        }
        let entries = checkout.snapshot().entries

        switch format {
        case .json:
            print(String(bytes: try InventoryRenderer.json(entries), encoding: .utf8) ?? "")

        case .text:
            printTable(entries)
        }

        // D19: how the targets were found. On standard error, so that the JSON stays the entries alone.
        for line in checkout.disclosures {
            Self.writeError("note: \(line)")
        }
        for line in checkout.warnings {
            Self.writeError("warning: \(line)")
        }
        for key in IdentityResolver.unresolvedCollisions(in: entries) {
            Self.writeError("warning: key still collides after tie-breaking: \(key.description)")
        }
    }

    private static func writeError(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }

    private func printTable(_ entries: [InventoryEntry]) {
        let frameworks = Dictionary(grouping: entries, by: \.framework)
            .map { "\($0.value.count) \($0.key)" }
            .sorted()
            .joined(separator: " · ")
        print("\(entries.count) tests (\(frameworks.isEmpty ? "none" : frameworks))\n")
        for entry in entries {
            var notes: [String] = []
            if entry.isParameterized { notes.append("parameterised") }
            notes += entry.flags.map(\.rawValue).sorted()
            notes += entry.traits
            let suffix = notes.isEmpty ? "" : "  [\(notes.joined(separator: ", "))]"
            // SW-14: the context hash after the body hash.
            let hashes = "\(entry.bodyHash.prefix(12))  ctx \(entry.contextHash.prefix(12))"
            print("\(entry.key.description)  \(entry.file):\(entry.span.start)  \(hashes)\(suffix)")
        }
    }
}
