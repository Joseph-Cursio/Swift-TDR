import ArgumentParser
import Foundation
import TDReviewCore
import TDReviewSwiftProfile

/// `td-review classify`: one change class per test between two commits (CL-1, §6.4), with
/// every changed path and its IN-6 class.
///
/// Reads committed trees only, so the checkout is never touched (NFR-4, D17). Each revision's
/// targets come from a syntactic read of its `Package.swift` (D19). Findings never give a
/// non-zero exit; usage errors, git errors and a package path with no `Package.swift` at
/// either revision (D23) exit 2 (RP-8).
struct ClassifyCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "classify",
        abstract: "Classify every test between two commits: unchanged, modified, new, dropped, silenced."
    )

    enum Format: String, ExpressibleByArgument, CaseIterable {
        case text, json
    }

    @Option(name: .long, help: "Base revision. Default: merge-base of the head and the default branch (IN-1).")
    var base: String?

    @Option(name: .long, help: "Head revision. Default: HEAD, which needs a working tree without uncommitted changes.")
    var head: String?

    @Option(name: .long, help: "Root of the SwiftPM package.")
    var packagePath: String = "."

    @Option(name: .long, help: "Output format: \(Format.allCases.map(\.rawValue).joined(separator: ", ")).")
    var format: Format = .text

    @Flag(
        name: .long,
        help: "Text only: list support-affected rows one by one, and unchanged rows too (JSON always lists every row)."
    )
    var all = false

    @Option(name: .long, help: ArgumentHelp(RunConfiguration.configHelp))
    var config: String?

    @Option(
        name: .long,
        help: ArgumentHelp(
            "Support scope (CL-2): target marks every test of a target whose support changed; callgraph marks only "
                + "the tests whose context reaches the changed helper (SW-14), labelled narrowed."
        )
    )
    var supportScope: SupportScope = .target

    /// RP-8, D24: an empty `--base` or `--head` is a usage error (exit 2), not a git error.
    func validate() throws {
        for (option, value) in [("--base", base), ("--head", head)] where value?.isEmpty == true {
            throw ValidationError("\(option) needs a revision; the value is empty")
        }
    }

    func run() throws {
        do {
            try classify()
        } catch let error as GitError {
            Self.writeError("error: \(error.description)")
            throw ExitCode(ExitStatus.usageOrConfigError.rawValue)
        } catch let error as MissingManifestError {
            Self.writeError("error: \(error.description)")
            throw ExitCode(ExitStatus.usageOrConfigError.rawValue)
        } catch let error as InvalidRevisionError {
            Self.writeError("error: \(error.description)")
            throw ExitCode(ExitStatus.usageOrConfigError.rawValue)
        } catch let error as MissingBaseError {
            Self.writeError("error: \(error.description)")
            throw ExitCode(ExitStatus.usageOrConfigError.rawValue)
        } catch let error as ConfigError {
            Self.writeError("error: \(error.description)")
            throw ExitCode(ExitStatus.usageOrConfigError.rawValue)
        }
    }

    private func classify() throws {
        let repository = try GitRepository.discover(containing: packagePath)
        let prefix = try repository.relativePrefix(of: packagePath)

        // D17, IN-3: with the default head, uncommitted edits would silently be left out.
        if head == nil {
            let dirty = try repository.dirtyTrackedPaths()
            if !dirty.isEmpty {
                Self.writeError(
                    """
                    working tree has uncommitted changes (IN-3); commit or stash them, or pass --head explicitly. \
                    --include-worktree is not built yet.
                    """
                )
                dirty.forEach { Self.writeError("  \($0)") }
                throw ExitCode(ExitStatus.usageOrConfigError.rawValue)
            }
        }

        let selection = try RevisionSelection.resolve(in: repository, base: base, head: head)
        let (resolved, loaded) = try RunConfiguration.resolve(
            repository: repository, selection: selection, packagePrefix: ChangedPathDiff.normalisedPrefix(prefix),
            explicitPath: config, commandLine: ResolvedConfig.CommandLine()
        )
        var result = try SwiftClassification.classify(
            repository: repository,
            base: selection.base,
            head: selection.head,
            packagePrefix: prefix,
            declarations: resolved.declarations,
            supportScope: supportScope
        )
        // CF-3: the classification reads only the declarations, so only they are shown.
        result.disclosures.append(resolved.declarationLine)
        // IN-1, D24: say so when there is nothing to compare.
        let listed = KnownFlakyChangeRenderer.warnings(
            loaded.knownFlakyChange, classified: result.rows, isShort: format == .text
        )
        result.warnings = selection.baseWarnings + ClassificationDisclosures.selectionWarnings(selection)
            + loaded.warnings + listed
            + result.warnings
        let header = ClassificationHeader(
            selection: selection,
            packagePath: prefix,
            toolVersion: TDReview.configuration.version,
            profile: SwiftProfile.name,
            profileVersion: SwiftProfile.version
        )

        switch format {
        case .text:
            let quoted = loaded.quotedWarnings.union(listed)
            let text = ClassificationRenderer.text(result: result, header: header, all: all, alreadyQuoted: quoted)
            print(text, terminator: "")

        case .json:
            print(String(bytes: try ClassificationRenderer.json(result: result, header: header), encoding: .utf8) ?? "")
        }
    }

    private static func writeError(_ line: String) {
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }
}
