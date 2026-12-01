import RevidCore

/// CL-7, E44: the production hunks of a revision pair, with their changed symbols.
///
/// The paths are the classification's changed paths of class `production`; their committed
/// blobs are diffed in process (``LineDiff``). An added file has no base side and a deleted
/// file no head side. A file that is not Swift gives hunks with no symbols.
enum SwiftProductionDiff {
    /// Every production hunk of `analysis`, sorted by ID (NFR-1).
    static func hunks(_ analysis: SwiftRevisionAnalysis, files: SwiftCommittedFiles) -> [ProductionHunk] {
        analysis.result.changedPaths
            .filter { $0.pathClass == .production }
            .flatMap { changed in
                // D19: an added or modified path is placed with the head layout, a deleted one
                // with the base layout.
                let layout = analysis.side(changed.change == .deleted ? .base : .head).package.layout
                return hunks(
                    of: changed,
                    base: changed.change == .added ? nil : files.text(of: changed.path, at: .base),
                    head: changed.change == .deleted ? nil : files.text(of: changed.path, at: .head),
                    module: module(of: changed.path, layout: layout)
                )
            }
            .sorted()
    }

    /// The hunks of one changed file, from its base and head text (`nil` where the side has no
    /// file), in order.
    static func hunks(of changed: ChangedPath, base: String?, head: String?, module: String?) -> [ProductionHunk] {
        let edits = LineDiff.edits(old: base.map(LineDiff.lines) ?? [], new: head.map(LineDiff.lines) ?? [])
        let isSwift = changed.path.hasSuffix(".swift")
        let baseIndex = isSwift ? base.map(SwiftDeclarationIndex.init(source:)) : nil
        let headIndex = isSwift ? head.map(SwiftDeclarationIndex.init(source:)) : nil
        let hunks = LineDiff.hunks(edits)
        let symbols = SwiftChangedSymbols.symbols(of: hunks, base: baseIndex, head: headIndex)
        return zip(hunks, symbols).map { hunk, symbols in
            ProductionHunk(
                id: hunk.id(path: changed.path),
                path: changed.path,
                module: module,
                change: changed.change,
                spans: hunk.spans,
                symbols: symbols
            )
        }
    }

    /// The production target `path` belongs to: under a static manifest, the target with the
    /// longest root holding it, when that target is not a test or test-support target (D19); by
    /// SwiftPM convention, `<Target>` in `Sources/<Target>/…` (or `Source`, `src`, `srcs`,
    /// `Plugins`). `nil` when neither applies.
    static func module(of path: String, layout: SwiftPackageLayout) -> String? {
        guard let targets = layout.targets else {
            let components = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
            let roots = LayoutBuilder.sourceDirectories + LayoutBuilder.pluginDirectories
            return components.count > 2 && roots.contains(components[0]) ? components[1] : nil
        }
        let owner = targets
            .filter { $0.root.isEmpty || path.hasPrefix($0.root + "/") }
            .max { ($0.root.count, $1.name) < ($1.root.count, $0.name) }
        guard let owner, owner.kind != .test, owner.kind != .testSupport else {
            return nil
        }
        return owner.name
    }
}
