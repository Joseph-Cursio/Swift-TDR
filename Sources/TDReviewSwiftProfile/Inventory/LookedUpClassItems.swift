import TDReviewCore

/// D9, D21: a class that ``OutsideSuperclassScan`` finds to be no test class at one revision only, because its
/// superclass changed in another target, turns its tests into support declarations there. Its own file says the same at
/// both, so they are no cause for the target's other tests, whether by D9 or by what a test reaches (#42).
enum LookedUpClassItems {
    /// Each side's targets without those declarations.
    static func removed(
        base: (scan: RevisionScan, files: RevisionFiles), head: (scan: RevisionScan, files: RevisionFiles)
    ) -> (base: [ModuleScan], head: [ModuleScan]) {
        guard !base.scan.lookedUpClasses.isEmpty || !head.scan.lookedUpClasses.isEmpty else {
            return (base.scan.modules, head.scan.modules)
        }
        let same = Set(base.files.built).intersection(head.files.built)
        let paths = Set(same.map(\.path))
        func kept(_ scan: RevisionScan, other: RevisionScan) -> [ModuleScan] {
            scan.modules.map { module in
                guard let classes = scan.lookedUpClasses[module.module] else { return module }
                return module.removingSupport(of: classes, in: paths, unlessIn: other.module(module.module))
            }
        }
        return (kept(base.scan, other: head.scan), kept(head.scan, other: base.scan))
    }
}
