import RevidCore

/// D9, D21: a class that ``OutsideSuperclassScan`` finds to be no test class at one revision only, because its
/// superclass changed in another target, turns its tests into support items there. Its own file says the same at both,
/// so they are no cause for the target's other tests.
enum LookedUpClassItems {
    /// One revision.
    struct Side {
        var items: [SupportItem]
        var scan: RevisionScan
        var files: RevisionFiles

        var texts: [String: String] {
            Dictionary(uniqueKeysWithValues: files.built.map { ($0.path, $0.contents) })
        }
    }

    /// Each side's support items without those.
    static func removed(base: Side, head: Side) -> (base: [SupportItem], head: [SupportItem]) {
        guard !base.scan.lookedUpClasses.isEmpty || !head.scan.lookedUpClasses.isEmpty else {
            return (base.items, head.items)
        }
        let (baseTexts, headTexts) = (base.texts, head.texts)
        func kept(_ side: Side, other: [SupportItem]) -> [SupportItem] {
            let there = Set(other)
            return side.items.filter { item in
                let classes = side.scan.lookedUpClasses[item.module]
                return classes?.contains(ModuleTypeIndex.key(item.suitePath)) != true || there.contains(item)
                    || baseTexts[item.file] != headTexts[item.file]
            }
        }
        return (kept(base, other: head.items), kept(head, other: base.items))
    }
}
