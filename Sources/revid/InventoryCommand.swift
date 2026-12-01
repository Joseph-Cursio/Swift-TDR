import ArgumentParser
import Foundation
import RevidCore
import RevidSwiftProfile

/// `revid inventory`: the static test inventory of one package revision (ID-1).
///
/// A development command: it shows what the Swift profile's `inventory`
/// operation sees, before any arm is built or run.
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
        let entries: [InventoryEntry]
        do {
            entries = try SwiftTestInventory.entries(inPackageAt: root)
        } catch {
            throw ValidationError("Could not read tests under \(root.path)/Tests: \(error.localizedDescription)")
        }

        switch format {
        case .json:
            print(String(bytes: try InventoryRenderer.json(entries), encoding: .utf8) ?? "")

        case .text:
            printTable(entries)
        }

        for key in IdentityResolver.unresolvedCollisions(in: entries) {
            let warning = "warning: key still collides after tie-breaking: \(key.description)\n"
            FileHandle.standardError.write(Data(warning.utf8))
        }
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
