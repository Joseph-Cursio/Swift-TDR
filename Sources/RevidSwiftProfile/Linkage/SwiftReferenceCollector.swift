import RevidCore

/// WL-1, E45: the names a test version references (its base version on the base tree, its head
/// version on the head tree), read from:
/// 1. the test body (the inventory entry's span);
/// 2. its DNC context (``DNCContextFinder``: the enclosing type's header and attributes, its
///    stored properties, initializers and `setUp` methods);
/// 3. the helpers those names reach in the test target and its SW-10 test-support targets
///    (``SwiftHelperIndex``), transitively.
///
/// Names are base names of references, member names, type names and operators, without the
/// version's own locals and closure parameters (``SwiftFileReferences``). The method has no
/// index, so it may over-link (E45).
enum SwiftReferenceCollector {
    /// The names `entry` references on `side`.
    static func names(of entry: InventoryEntry, in side: SwiftLinkageSide) -> Set<String> {
        guard let source = side.sources[entry.file], let references = side.references[entry.file] else {
            return []
        }
        let direct = directNames(of: entry, source: source, references: references)
        guard let helpers = side.helpers[entry.key.module] else {
            return direct
        }
        return helpers.closure(of: direct, references: side.references)
    }

    /// The names on the lines of the test body and its DNC context.
    static func directNames(of entry: InventoryEntry, source: String, references: SwiftFileReferences) -> Set<String> {
        let context = DNCContextFinder.context(ofTestAt: entry.span.start, in: source)
        return references.names(in: [entry.span] + context)
    }
}
