/// D9: the support items that a test present at both revisions could reach, so that a change
/// to them may matter. Everything else is counted; an item is left out only when no such test
/// can reach it:
///
/// - an item declared inside a test suite (a type, or an extension of one, that holds tests or
///   undiscovered candidates) that has no declaration at the other revision, suite attributes
///   included: only that suite's own tests, which are New or Dropped, can see it. A type that
///   holds no tests (a fixture type, or an extension of a production type such as
///   `extension JSONSerialization`) is never left out this way: an existing test may call a
///   helper added to it;
/// - a `private` / `fileprivate` declaration in a file that exists on only one side. A file
///   counts as existing at the other side when it is there by path, or when it holds a test matched
///   to one there (by key or by identical body, whatever else shares its name), or a non-private
///   item that is there too (a moved or renamed file), so a private helper of tests that moved
///   with their file still counts.
///
/// Type and file presence come from the snapshots: entries, undiscovered candidates and support
/// items. A type that is only an empty shell at a revision is not seen there.
struct SupportItemReach {
    /// A suite, or any enclosing suite prefix, within one module.
    private struct SuiteID: Hashable {
        var module: String
        var path: [String]
    }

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

    /// `pairs`: the tests present at both revisions, as ``TestMatcher`` matched them.
    init(base: InventorySnapshot, head: InventorySnapshot, pairs: [TestMatcher.Pair]) {
        let baseSuites = Self.suites(in: base)
        let headSuites = Self.suites(in: head)
        countedBaseItems = Self.counted(
            in: base, other: head, matchedFiles: Set(pairs.map(\.base.file)),
            oneSidedTestSuites: Self.testSuites(in: base).subtracting(headSuites)
        )
        countedHeadItems = Self.counted(
            in: head, other: base, matchedFiles: Set(pairs.map(\.head.file)),
            oneSidedTestSuites: Self.testSuites(in: head).subtracting(baseSuites)
        )
        let moved = pairs.filter { $0.base.file != $0.head.file }
        copiedBaseItems = Self.copied(
            countedBaseItems, other: head,
            counterparts: Dictionary(grouping: moved, by: \.base.file).mapValues { Set($0.map(\.head.file)) }
        )
        copiedHeadItems = Self.copied(
            countedHeadItems, other: base,
            counterparts: Dictionary(grouping: moved, by: \.head.file).mapValues { Set($0.map(\.base.file)) }
        )
    }

    /// Whether the item of `signature` in `file`, of the head revision or the base, is a private one that its file's
    /// matched tests had at the other revision too, word for word: in another target or a split file it has no
    /// partner to cancel it, but nothing changed for them.
    func isCopied(_ signature: SupportAnalysis.ItemSignature, in file: String, atHead: Bool) -> Bool {
        (atHead ? copiedHeadItems : copiedBaseItems).contains(
            PlacedItem(file: file, suitePath: signature.suitePath, text: signature.text)
        )
    }

    /// The private `items` of files missing at `other` that every counterpart file of their file holds there.
    /// Every one, since a test from a file that held another version of the helper did see a change.
    private static func copied(
        _ items: [SupportItem], other: InventorySnapshot, counterparts: [String: Set<String>]
    ) -> Set<PlacedItem> {
        guard !counterparts.isEmpty else { return [] }
        let otherFiles = files(in: other)
        let there = Set(other.supportItems.map { item in
            PlacedItem(file: item.file, suitePath: item.suitePath, text: item.text)
        })
        let found = items.filter { item in
            guard let matched = counterparts[item.file], !otherFiles.contains(item.file) else { return false }
            return isPrivateDeclaration(item) && matched.allSatisfy { file in
                there.contains(PlacedItem(file: file, suitePath: item.suitePath, text: item.text))
            }
        }
        return Set(found.map { PlacedItem(file: $0.file, suitePath: $0.suitePath, text: $0.text) })
    }

    /// `side`'s items, without those of a type missing at `other` and without private items of
    /// a file with no counterpart at `other`.
    private static func counted(
        in side: InventorySnapshot,
        other: InventorySnapshot,
        matchedFiles: Set<String>,
        oneSidedTestSuites: Set<SuiteID>
    ) -> [SupportItem] {
        // An item inside a one-sided test suite (or a type nested in one) is out of reach.
        let typed = side.supportItems.filter { item in
            !item.suitePath.indices.contains { index in
                oneSidedTestSuites.contains(SuiteID(module: item.module, path: Array(item.suitePath.prefix(index + 1))))
            }
        }
        guard typed.contains(where: isPrivateDeclaration) else { return typed }

        let otherSignatures = Set(other.supportItems.map(SupportAnalysis.ItemSignature.init))
        var anchoredFiles = files(in: other).union(matchedFiles)
        for item in side.supportItems where !isPrivateDeclaration(item) {
            if otherSignatures.contains(SupportAnalysis.ItemSignature(item)) {
                anchoredFiles.insert(item.file)
            }
        }
        return typed.filter { !isPrivateDeclaration($0) || anchoredFiles.contains($0.file) }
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

    /// The files a snapshot knows about: those of its entries, undiscovered candidates and items.
    private static func files(in snapshot: InventorySnapshot) -> Set<String> {
        Set(snapshot.entries.map(\.file) + snapshot.undiscovered.map(\.file) + snapshot.supportItems.map(\.file))
    }

    /// D9: the test suites on a side: the suite paths (not their prefixes) of its entries and
    /// undiscovered candidates.
    private static func testSuites(in snapshot: InventorySnapshot) -> Set<SuiteID> {
        Set(
            snapshot.entries.map { SuiteID(module: $0.key.module, path: $0.key.suitePath) }
                + snapshot.undiscovered.map { SuiteID(module: $0.key.module, path: $0.key.suitePath) }
        ).filter { !$0.path.isEmpty }
    }

    /// D9: a suite exists on a side when an entry key, an undiscovered key or a support
    /// item there has its module and its suite path, or a path it is a prefix of.
    private static func suites(in snapshot: InventorySnapshot) -> Set<SuiteID> {
        var suites = Set<SuiteID>()
        func insertPrefixes(module: String, path: [String]) {
            for length in 0...path.count {
                suites.insert(SuiteID(module: module, path: Array(path.prefix(length))))
            }
        }
        for entry in snapshot.entries {
            insertPrefixes(module: entry.key.module, path: entry.key.suitePath)
        }
        for function in snapshot.undiscovered {
            insertPrefixes(module: function.key.module, path: function.key.suitePath)
        }
        for item in snapshot.supportItems {
            insertPrefixes(module: item.module, path: item.suitePath)
        }
        return suites
    }
}
