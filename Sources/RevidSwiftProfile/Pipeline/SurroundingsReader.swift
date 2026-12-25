import RevidCore
import SwiftParser

/// D9 (#48): reads ``TargetSurroundings`` for the targets that tests moved between, from committed objects (NFR-4).
struct SurroundingsReader {
    /// One revision of the package.
    struct Side {
        var blobs: [String: String]
        var layout: SwiftPackageLayout
    }

    typealias ByTarget = [String: TargetSurroundings]

    let repository: GitRepository
    let packagePrefix: String
    let undecodablePaths: Set<String>
    let base: Side
    let head: Side

    /// What each target in `moves` has around it, by target, at either revision. A test-support target is read only
    /// when a test moved between targets whose test-support files differ, and then at both revisions for both targets,
    /// so that their other tests read the same on both sides.
    func read(_ moves: Set<TargetMove>) throws -> (base: ByTarget, head: ByTarget) {
        let targets = Set(moves.flatMap { [$0.from, $0.to] })
        let (baseFiles, headFiles) = (swiftFiles(base), swiftFiles(head))
        let differing = moves.filter { move in
            Self.support(of: move.from, in: baseFiles) != Self.support(of: move.to, in: headFiles)
        }
        let supported = Set(differing.flatMap { [$0.from, $0.to] })
        func surroundings(_ side: Side, _ files: RevisionSwiftFiles) throws -> ByTarget {
            let resources = resources(of: targets, in: side)
            let support = try support(of: supported, in: files)
            return Dictionary(uniqueKeysWithValues: targets.map { target in
                (target, TargetSurroundings(resources: resources[target] ?? [], support: support[target] ?? []))
            })
        }
        return (try surroundings(base, baseFiles), try surroundings(head, headFiles))
    }

    private func swiftFiles(_ side: Side) -> RevisionSwiftFiles {
        RevisionSwiftFiles(
            repository: repository, blobs: side.blobs, packagePrefix: packagePrefix, layout: side.layout,
            undecodablePaths: undecodablePaths
        )
    }

    /// The resources of each target, without a name that files of different contents share there.
    private func resources(of targets: Set<String>, in side: Side) -> [String: [ReachedSupport]] {
        var byTarget: [String: [String: [ReachedSupport]]] = [:]
        for (repoPath, sha) in side.blobs where !undecodablePaths.contains(repoPath) {
            guard let path = ChangedPathDiff.packageRelativePath(repoPath, prefix: packagePrefix) else { continue }
            let place = side.layout.classify(path)
            guard place.pathClass == .resourceOrSnapshot, let target = place.module, targets.contains(target) else {
                continue
            }
            let name = TargetSurroundings.fileName(path)
            byTarget[target, default: [:]][name, default: []].append(
                ReachedSupport(file: path, text: sha, kind: .resource(name))
            )
        }
        return byTarget.mapValues { byName in
            byName.values.compactMap { files in
                Set(files.map(\.text)).count == 1 ? files.min { $0.file < $1.file } : nil
            }
        }
    }

    /// Each target's test-support targets, scanned.
    private func support(
        of targets: Set<String>, in files: RevisionSwiftFiles
    ) throws -> [String: [TargetSurroundings.SupportTarget]] {
        let places = files.files.filter { !Self.dependents($0).isDisjoint(with: targets) }
        guard !places.isEmpty else { return [:] }
        let paths = Set(places.map(\.path))
        let texts = try files.sources { paths.contains($0.path) }
        let contents = Dictionary(uniqueKeysWithValues: texts.map { ($0.path, $0.contents) })
        var support: [String: [TargetSurroundings.SupportTarget]] = [:]
        for (name, own) in Dictionary(grouping: places, by: { $0.place.module ?? "" }).sorted(by: { $0.key < $1.key }) {
            let trees = own.compactMap { file in
                contents[file.path].map { (path: file.path, tree: Parser.parse(source: $0)) }
            }
            let scanned = TargetSurroundings.SupportTarget(
                module: TestModuleNames.module(ofTarget: name), reach: ModuleScan(module: name, files: trees).reach
            )
            for target in Set(own.flatMap(Self.dependents)).intersection(targets) {
                support[target, default: []].append(scanned)
            }
        }
        return support
    }

    /// The test-support files that `target` can use, by path, with their contents' hashes.
    private static func support(of target: String, in files: RevisionSwiftFiles) -> [String: String] {
        let own = files.files.filter { dependents($0).contains(target) }
        return Dictionary(uniqueKeysWithValues: own.map { ($0.path, $0.sha) })
    }

    private static func dependents(_ file: RevisionSwiftFiles.File) -> Set<String> {
        file.place.pathClass == .testSupport ? Set(file.place.dependentTestModules) : []
    }
}
