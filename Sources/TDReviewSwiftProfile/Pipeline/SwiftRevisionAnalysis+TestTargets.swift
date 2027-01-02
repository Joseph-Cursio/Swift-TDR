import SwiftParser
import SwiftSyntax
import TDReviewCore

extension SwiftRevisionAnalysis {
    /// SW-9, E155: the test targets that the new code has, sorted, under the names that the old code's tests have.
    ///
    /// A target of the old code is among them when the new manifest declares it. A manifest that isn't static can't
    /// say so for certain (D19). There a target also counts as kept when a string in the manifest is its name, and,
    /// unless every target call of both manifests could be read (D25), when anything else of it is left: a Swift file
    /// in a folder that held its tests, or one of its tests, wherever it is now.
    public var headTestTargets: [String] {
        let layout = head.package.layout
        let declared = Set(layout.testModules)
        guard layout.targets == nil || base.package.layout.targets == nil else {
            return declared.sorted()
        }
        var kept = declared
        if layout.targets == nil, let manifest = head.package.manifest {
            kept.formUnion(Self.strings(in: manifest).intersection(base.package.layout.testModules))
        }
        if !Self.namesEveryTarget(base.package.layout) || !Self.namesEveryTarget(layout) {
            kept.formUnion(result.rows.filter { $0.headKey != nil }.compactMap { $0.baseKey?.module })
            kept.formUnion(targetsWithFilesLeft)
        }
        return kept.sorted()
    }

    /// The old code's test targets that had a test file in a folder where the new code has a Swift file.
    private var targetsWithFilesLeft: [String] {
        let folders = Set(head.package.paths.filter { $0.hasSuffix(".swift") }.map(Self.folder))
        return base.package.paths.filter { folders.contains(Self.folder(of: $0)) }
            .compactMap(base.package.layout.testModule(forSwiftFile:))
    }

    /// Whether the names of all of a manifest's targets were read.
    private static func namesEveryTarget(_ layout: SwiftPackageLayout) -> Bool {
        layout.targets != nil || layout.literalTargets.isComplete
    }

    private static func folder(of path: String) -> String {
        path.split(separator: "/").dropLast().joined(separator: "/")
    }

    /// The text of each string literal in `manifest`, comments left out.
    private static func strings(in manifest: String) -> Set<String> {
        Set(Parser.parse(source: manifest).tokens(viewMode: .sourceAccurate).compactMap { token in
            guard case .stringSegment(let text) = token.tokenKind else { return nil }
            return text
        })
    }
}
