import SwiftParser
import TDReviewCore

/// D9 (#48): reads ``TargetSurroundings`` for the targets that tests moved between, from committed objects (NFR-4).
struct SurroundingsReader {
    typealias ByTarget = [String: TargetSurroundings]

    let package: PackageSwiftFiles

    /// What each target in `moves` has around it, by target, at either revision. A test-support target is read only
    /// when a test moved between targets whose test-support files differ, and then at both revisions for both targets,
    /// so that their other tests read the same on both sides.
    func read(_ moves: Set<TargetMove>) throws -> (base: ByTarget, head: ByTarget) {
        let targets = Set(moves.flatMap { [$0.from, $0.to] })
        let (baseFiles, headFiles) = (package.files(.base), package.files(.head))
        let differing = moves.filter { move in
            Self.support(of: move.from, in: baseFiles) != Self.support(of: move.to, in: headFiles)
        }
        let supported = Set(differing.flatMap { [$0.from, $0.to] })
        func surroundings(_ revision: Revision, _ files: RevisionSwiftFiles) throws -> ByTarget {
            let resources = resources(of: targets, at: revision)
            let support = try support(of: supported, in: files)
            return Dictionary(uniqueKeysWithValues: targets.map { target in
                (target, TargetSurroundings(resources: resources[target] ?? [], support: support[target] ?? []))
            })
        }
        return (try surroundings(.base, baseFiles), try surroundings(.head, headFiles))
    }

    /// The resources of each target, without a name that files of different contents share there.
    private func resources(of targets: Set<String>, at revision: Revision) -> [String: [ReachedSupport]] {
        let files = package.resources(of: targets, at: revision)
        return Dictionary(grouping: files) { $0.place.module ?? "" }.mapValues { own in
            Dictionary(grouping: own) { TargetSurroundings.fileName($0.path) }.compactMap { name, files in
                guard let file = files.first, files.allSatisfy({ $0.sha == file.sha }) else { return nil }
                return ReachedSupport(file: file.path, text: file.sha, kind: .resource(name))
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
