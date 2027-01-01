import Synchronization
import TDReviewCore

/// D12: what the package declares at base and at head, to tell a renamed helper from another function.
///
/// The files are loaded at the first question, which most pull requests never ask, and only those that seem to
/// declare a name in question are parsed.
final class PackageDeclarations: Sendable {
    /// One Swift file of the package. A `private` declaration, or one named without its type, is a test's only when it
    /// is in test code.
    struct File: Hashable {
        var source: SourceFile
        var isTestCode: Bool
    }

    typealias Sources = (base: [File], head: [File])

    /// Where a declaration of a name is: a renamed helper leaves its place, whatever else has its name.
    private struct Place: Hashable {
        var container: String?
        var isFunction: Bool
    }

    /// The declarations of one name.
    private struct Standing {
        /// The types it makes a value of when called: of a type its own name, of a case its enum.
        var made: Set<String> = []
        /// The types its declarations return, at either revision.
        var returned: Set<String> = []
        /// A file that is the same at both revisions declares it.
        var isInUnchangedFile = false
        /// How many each place has, in the files that differ.
        var base: [Place: Int] = [:]
        var head: [Place: Int] = [:]

        /// Declared at base, and every declaration is still there.
        var isKept: Bool {
            (isInUnchangedFile || !base.isEmpty) && base.allSatisfy { head[$0.key, default: 0] >= $0.value }
        }

        /// Declared at head, and every declaration was already there.
        var isOld: Bool {
            (isInUnchangedFile || !head.isEmpty) && head.allSatisfy { base[$0.key, default: 0] >= $0.value }
        }

        /// The package declares it at `isBase`'s revision.
        func isDeclared(atBase isBase: Bool) -> Bool {
            isInUnchangedFile || !(isBase ? base : head).isEmpty
        }

        /// `User(…)` and a helper that returns a `User`: a value made another way, not another function.
        func makesSame(as other: Self) -> Bool {
            !made.isDisjoint(with: other.returned) || !other.made.isDisjoint(with: returned)
        }
    }

    private struct Files {
        var unchanged: [File]
        var base: [File]
        var head: [File]
    }

    private struct Question: Hashable {
        var name: String
        var uses: Set<CalledNames.Use>
    }

    private struct State {
        var files: Files?
        var failure: (any Error)?
        var standings: [Question: Standing] = [:]
        var names: [File: [DeclaredName]] = [:]
        var productionMembers: [String: [DeclaredName]] = [:]
    }

    private let load: @Sendable () throws -> Sources
    private let state = Mutex(State())

    init(load: @escaping @Sendable () throws -> Sources) {
        self.load = load
    }

    /// Whether a value that no longer names `removed` and now names `added` calls another function: of the names the
    /// package declares, each removed one is still declared at head and each added one already was at base. A name it
    /// doesn't declare proves nothing, nor does a constructor replaced by a helper that returns its type, or the
    /// reverse; and with none on either side nothing was replaced.
    ///
    /// - Returns: the names replaced and the ones in their place, or `nil` when it calls no other function.
    func replacement(of removed: CalledNames, by added: CalledNames) -> NameReplacement? {
        guard !removed.uses.isEmpty, !added.uses.isEmpty else {
            return nil
        }
        return state.withLock { state in
            func standings(_ names: CalledNames, atBase isBase: Bool) -> [(name: String, standing: Standing)] {
                names.uses.sorted { $0.key < $1.key }
                    .map { ($0.key, standing(of: Question(name: $0.key, uses: $0.value), state: &state)) }
                    .filter { $0.standing.isDeclared(atBase: isBase) }
            }
            let new = standings(added, atBase: false)
            guard !new.isEmpty, new.allSatisfy(\.standing.isOld) else {
                return nil
            }
            let old = standings(removed, atBase: true)
            guard old.allSatisfy(\.standing.isKept) else {
                return nil
            }
            let gone = old.filter { name in !new.contains { name.standing.makesSame(as: $0.standing) } }
            let came = new.filter { name in !old.contains { name.standing.makesSame(as: $0.standing) } }
            return gone.isEmpty || came.isEmpty ? nil : NameReplacement(old: gone.map(\.name), new: came.map(\.name))
        }
    }

    /// E149: whether a type the package declares is called `new` at head and was called `old` at base: the one is gone,
    /// the other came.
    func isRenamedType(from old: String, to new: String) -> Bool {
        state.withLock { state in
            let gone = standing(of: Question(name: old, uses: [.type]), state: &state)
            let came = standing(of: Question(name: new, uses: [.type]), state: &state)
            return gone.isDeclared(atBase: true) && !gone.isDeclared(atBase: false)
                && came.isDeclared(atBase: false) && !came.isDeclared(atBase: true)
        }
    }

    /// E142: the names in `names` that production code declares, at either revision, as a function, a property or an
    /// enum case that the use can mean.
    func productionMembers(in names: CalledNames) -> Set<String> {
        state.withLock { state in
            Set(names.uses.filter { name, uses in
                productionMembers(named: name, state: &state).contains { member in
                    uses.contains { member.canBe($0, isTestCode: false) }
                }
            }
            .keys)
        }
    }

    /// Throws what kept the files from being read, if anything did: every answer was `false` then.
    func checkLoaded() throws {
        if let failure = state.withLock(\.failure) {
            throw failure
        }
    }

    // MARK: Private

    private func declared(_ name: String, in file: File, state: inout State) -> [DeclaredName] {
        guard DeclarationSearch.mayDeclare(name, in: file.source.contents) else {
            return []
        }
        let names = state.names[file] ?? DeclaredName.all(in: file.source.contents)
        state.names[file] = names
        return names.filter { $0.name == name }
    }

    /// Searched once for each name: many tests name the same few.
    private func productionMembers(named name: String, state: inout State) -> [DeclaredName] {
        if let known = state.productionMembers[name] {
            return known
        }
        let files = files(&state)
        var members: [DeclaredName] = []
        for file in files.unchanged + files.base + files.head where !file.isTestCode {
            members += declared(name, in: file, state: &state).filter { $0.kind != .type }
        }
        state.productionMembers[name] = members
        return members
    }

    private func standing(of question: Question, state: inout State) -> Standing {
        if let known = state.standings[question] {
            return known
        }
        let files = files(&state)
        var returned: Set<String> = []
        var made: Set<String> = question.uses == [.type] ? [] : [question.name]
        func places(_ file: File) -> [Place] {
            let meant = declared(question.name, in: file, state: &state).filter { declared in
                question.uses.contains { declared.canBe($0, isTestCode: file.isTestCode) }
            }
            returned.formUnion(meant.flatMap(\.returned))
            made.formUnion(meant.compactMap(\.caseOf))
            return meant.map { Place(container: $0.container, isFunction: $0.isFunction) }
        }
        func counted(_ files: [File]) -> [Place: Int] {
            Dictionary(files.flatMap(places).map { ($0, 1) }, uniquingKeysWith: +)
        }
        var standing = Standing(base: counted(files.base), head: counted(files.head))
        standing.isInUnchangedFile = !files.unchanged.flatMap(places).isEmpty
        standing.returned = returned
        standing.made = made
        state.standings[question] = standing
        return standing
    }

    private func files(_ state: inout State) -> Files {
        if let files = state.files {
            return files
        }
        var sources: Sources = ([], [])
        do {
            sources = try load()
        } catch {
            state.failure = error
        }
        let shared = Set(sources.base).intersection(sources.head)
        let files = Files(
            unchanged: sources.base.filter(shared.contains),
            base: sources.base.filter { !shared.contains($0) },
            head: sources.head.filter { !shared.contains($0) }
        )
        state.files = files
        return files
    }
}
