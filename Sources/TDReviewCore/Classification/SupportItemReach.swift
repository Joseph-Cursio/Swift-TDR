/// D9: the support items that a test present at both revisions could reach, so that a change
/// to them may matter. Everything else is counted; an item is left out only when no such test
/// can reach it:
///
/// - an item declared inside a test suite (a type, or an extension of one, that holds tests or
///   undiscovered candidates) that has no declaration at the other revision and holds no test matched
///   to one there, suite attributes included: only that suite's own tests, which are New or Dropped, can
///   see it. A suite whose tests were matched was renamed, nested or moved, so its items count, compared
///   with its counterpart's (``SuiteCounterparts``); so do those of a suite declared in one, when that
///   suite was there before, whether or not its own tests were matched. A type that
///   holds no tests (a fixture type, or an extension of a production type such as
///   `extension JSONSerialization`) is never left out this way: an existing test may call a
///   helper added to it;
/// - a `private` / `fileprivate` declaration in a file that exists on only one side. A file counts as existing at
///   the other side when it is there by path, or when it holds a test matched to one there (by key or by identical
///   body, whatever else shares its name), or a non-private item or a folded assertion helper (E106) that is there
///   too (a moved or renamed file), so a private helper of tests that moved with their file still counts.
///
/// Type and file presence come from ``SupportRevision``.
struct SupportItemReach {
    private typealias SuiteID = SupportRevision.SuiteID
    private typealias ItemSignature = SupportAnalysis.ItemSignature

    /// A private item where it is declared, whatever its module.
    private struct PlacedItem: Hashable {
        var file: String
        var suitePath: [String]
        var text: String
    }

    /// The base revision's items that count.
    let countedBaseItems: [SupportItem]
    /// The head revision's items that count.
    let countedHeadItems: [SupportItem]
    /// Private items of one-side files that moved or were copied unchanged with their tests.
    private let copiedBaseItems: Set<PlacedItem>
    private let copiedHeadItems: Set<PlacedItem>
    /// Items of renamed, nested or moved suites that their counterparts hold unchanged.
    private let renamedBaseItems: Set<SupportAnalysis.ItemSignature>
    private let renamedHeadItems: Set<SupportAnalysis.ItemSignature>
    private let baseCounterparts: SuiteCounterparts
    /// For each base file the head does not have, the head modules of the tests that were in it, with its own module
    /// when an item the head still has in that module keeps it in reach there.
    private var modulesByGoneFile: [String: Set<String>] = [:]

    /// `pairs`: the tests present at both revisions, as ``TestMatcher`` matched them.
    init(base: InventorySnapshot, head: InventorySnapshot, pairs: [TestMatcher.Pair]) {
        let (before, after) = (SupportRevision(base), SupportRevision(head))
        let matches = Set(pairs.map { pair in
            SuiteCounterparts.Match(own: Self.suite(of: pair.base), other: Self.suite(of: pair.head))
        })
        let reversed = Set(matches.map { SuiteCounterparts.Match(own: $0.other, other: $0.own) })
        let atBase = SuiteCounterparts(matches: matches, own: before, other: after)
        let atHead = SuiteCounterparts(matches: reversed, own: after, other: before)
        baseCounterparts = atBase
        renamedBaseItems = Set(before.itemCounts.keys.filter(atBase.isCopied))
        renamedHeadItems = Set(after.itemCounts.keys.filter(atHead.isCopied))
        let baseShared = Self.sharedFiles(of: before, with: after, renamed: renamedBaseItems)
        let headShared = Self.sharedFiles(of: after, with: before, renamed: renamedHeadItems)
        countedBaseItems = Self.counted(
            in: before, other: after, anchoredFiles: baseShared.union(pairs.map(\.base.file)),
            counterparts: atBase
        )
        countedHeadItems = Self.counted(
            in: after, other: before, anchoredFiles: headShared.union(pairs.map(\.head.file)),
            counterparts: atHead
        )
        let keptItems = renamedBaseItems.filter { atBase.modules(holdingCopyOf: $0).contains($0.module) }
        let keptFiles = Self.sharedFiles(of: before, with: after, renamed: keptItems)
        for pair in pairs where !after.files.contains(pair.base.file) {
            modulesByGoneFile[pair.base.file, default: []].insert(pair.head.key.module)
            if keptFiles.contains(pair.base.file) {
                modulesByGoneFile[pair.base.file, default: []].insert(pair.base.key.module)
            }
        }
        let moved = pairs.filter { $0.base.file != $0.head.file }
        copiedBaseItems = Self.copied(
            countedBaseItems, other: after,
            counterparts: Dictionary(grouping: moved, by: \.base.file).mapValues { Set($0.map(\.head.file)) }
        )
        copiedHeadItems = Self.copied(
            countedHeadItems, other: before,
            counterparts: Dictionary(grouping: moved, by: \.head.file).mapValues { Set($0.map(\.base.file)) }
        )
    }

    /// Whether the item of `signature` in `file`, of the head revision or the base, is one that its renamed suite's
    /// matched tests had at the other revision too, or a private one that its file's had, word for word: in another
    /// suite, another target or a split file it has no partner to cancel it, but nothing changed for them.
    func isCopied(_ signature: SupportAnalysis.ItemSignature, in file: String, atHead: Bool) -> Bool {
        if (atHead ? renamedHeadItems : renamedBaseItems).contains(signature) { return true }
        return (atHead ? copiedHeadItems : copiedBaseItems).contains(
            PlacedItem(file: file, suitePath: signature.suitePath, text: signature.text)
        )
    }

    /// The modules whose tests a base item of `signature` in `file`, gone at head, could matter to: its own, or where
    /// the tests that could reach it went, when its suite or (for a private item) its file is gone.
    func modules(reachingBase signature: SupportAnalysis.ItemSignature, in file: String) -> Set<String> {
        if let modules = baseCounterparts.modules(reaching: signature) { return modules }
        guard signature.kind == .declaration, Self.isFilePrivate(signature.text) else { return [signature.module] }
        return modulesByGoneFile[file] ?? [signature.module]
    }

    /// The private `items` of files missing at `other` that every counterpart file of their file holds there.
    /// Every one, since a test from a file that held another version of the helper did see a change.
    private static func copied(
        _ items: [SupportItem], other: SupportRevision, counterparts: [String: Set<String>]
    ) -> Set<PlacedItem> {
        guard !counterparts.isEmpty else { return [] }
        let there = Set(other.items.map { item in
            PlacedItem(file: item.file, suitePath: item.suitePath, text: item.text)
        })
        let found = items.filter { item in
            guard let matched = counterparts[item.file], !other.files.contains(item.file) else { return false }
            return isPrivateDeclaration(item) && matched.allSatisfy { file in
                there.contains(PlacedItem(file: file, suitePath: item.suitePath, text: item.text))
            }
        }
        return Set(found.map { PlacedItem(file: $0.file, suitePath: $0.suitePath, text: $0.text) })
    }

    /// The files of `side` with a non-private item, or a folded assertion helper (E106), that `other` holds too, if
    /// in a renamed suite.
    private static func sharedFiles(
        of side: SupportRevision, with other: SupportRevision, renamed: Set<ItemSignature>
    ) -> Set<String> {
        let shared = side.items.filter { item in
            let signature = ItemSignature(item)
            return !isPrivateDeclaration(item) && (other.itemCounts[signature] != nil || renamed.contains(signature))
        }
        return side.foldedHelperFiles(sharedWith: other).union(shared.map(\.file))
    }

    /// `side`'s items, without those of a test suite `other` does not have and no matched test can reach, and without
    /// private items of a file `other` does not have that is not one of `anchoredFiles`.
    private static func counted(
        in side: SupportRevision,
        other: SupportRevision,
        anchoredFiles: Set<String>,
        counterparts: SuiteCounterparts
    ) -> [SupportItem] {
        // An item inside such a suite (or a type nested in one) is out of reach.
        let unreachable = side.testSuites.subtracting(other.suites).filter { !counterparts.isReachable($0) }
        return side.items.filter { item in
            let suite = SuiteID(module: item.module, path: item.suitePath)
            guard unreachable.isDisjoint(with: SupportRevision.prefixes(of: suite)) else { return false }
            return !isPrivateDeclaration(item) || other.files.contains(item.file) || anchoredFiles.contains(item.file)
        }
    }

    private static func isPrivateDeclaration(_ item: SupportItem) -> Bool {
        item.kind == .declaration && isFilePrivate(item.text)
    }

    /// Whether the declaration's leading modifiers include `private` or `fileprivate` (not
    /// `private(set)`, which leaves the getter visible). `text` is token text joined by single
    /// spaces, possibly after enclosing `#if` clauses; attributes and their arguments are
    /// skipped, and the scan stops at the first token that is not a modifier.
    static func isFilePrivate(_ text: String) -> Bool {
        let tokens = text.split(separator: " ").map(String.init)
        var index = 0
        var inCondition = false
        while index < tokens.count {
            let token = tokens[index]
            if token.hasPrefix("#") {
                // An enclosing `#if` / `#elseif` condition runs until the next modifier or attribute.
                inCondition = token == "#if" || token == "#elseif"
                index += 1
            } else if token == "@" {
                inCondition = false
                index = afterGroup(tokens, from: index + 2)
            } else if modifiers.contains(token) {
                inCondition = false
                let next = index + 1 < tokens.count ? tokens[index + 1] : ""
                if token == "private" || token == "fileprivate", next != "(" {
                    return true
                }
                index = afterGroup(tokens, from: index + 1)
            } else if inCondition {
                index += 1
            } else {
                return false
            }
        }
        return false
    }

    /// The index after a parenthesised group starting at `index`, or `index` when there is none.
    private static func afterGroup(_ tokens: [String], from index: Int) -> Int {
        guard index < tokens.count, tokens[index] == "(" else { return index }
        var depth = 0
        var position = index
        while position < tokens.count {
            if tokens[position] == "(" { depth += 1 }
            if tokens[position] == ")" { depth -= 1 }
            position += 1
            if depth == 0 { break }
        }
        return position
    }

    /// Declaration modifiers that may come before `private` / `fileprivate`.
    private static let modifiers: Set<String> = [
        "public", "package", "internal", "fileprivate", "private", "open", "static", "class", "final",
        "override", "required", "convenience", "mutating", "nonmutating", "lazy", "weak", "unowned",
        "dynamic", "optional", "nonisolated", "indirect", "prefix", "postfix", "infix", "distributed",
        "consuming", "borrowing", "isolated", "__consuming",
    ]

    private static func suite(of test: InventoryEntry) -> SuiteID {
        SuiteID(module: test.key.module, path: test.key.suitePath)
    }
}
