import TDReviewCore

/// NO-3: where a recorded failure sits relative to its test body, from the arm's own
/// inventory: inside the test's declaration, or inside an assertion helper the test folds
/// (E106, amends E8) → `assertion`; inside setup code (``SetupSpanFinder``) → `setup`;
/// anywhere else → `outside` (E8). A `#fileID`-spelled issue path names a file of the test's
/// own target through ``fileIDs`` (E90).
public struct FailureSiteLocator: Sendable {
    private struct Place: Hashable {
        var module: String
        var suitePath: [String]
        var name: String
        var file: String
    }

    /// A test's identity without its declaring file or tie-breaker.
    private struct Identity: Hashable {
        var module: String
        var suitePath: [String]
        var name: String

        init(_ key: TestKey) {
            module = key.module
            suitePath = key.suitePath
            name = key.name
        }
    }

    /// Several for declarations that share a place: an `#if`'s branches, or overloads (E119).
    private var testSpans: [Place: [LineSpan]] = [:]
    /// E90: the files that declare each test.
    private var declaringFiles: [Identity: Set<String>] = [:]
    /// E106: the declarations of the assertion helpers each test folds, matched on the issue's
    /// path alone (an XCTest issue names no declaring file).
    private var helperSpans: [Identity: [FoldedHelper]] = [:]
    private var setupSpans: [String: [LineSpan]] = [:]
    /// NO-2, NO-3, E90: the test files a `#fileID`-spelled issue path can name.
    public private(set) var fileIDs: FileIDIndex

    /// `entries` are the arm's inventory (file paths relative to the package root);
    /// `setupSpans` the setup code of each test file, by the same paths; `fileIDs` the
    /// revision's test files by module, for `#fileID`-spelled issue paths (E90).
    public init(entries: [InventoryEntry], setupSpans: [String: [LineSpan]], fileIDs: FileIDIndex = .empty) {
        for entry in entries {
            testSpans[Self.place(entry.key, file: entry.file), default: []].append(entry.span)
            declaringFiles[Identity(entry.key), default: []].insert(entry.file)
            if let helpers = entry.fold?.helpers, !helpers.isEmpty {
                helperSpans[Identity(entry.key), default: []] += helpers
            }
        }
        self.setupSpans = setupSpans
        self.fileIDs = fileIDs
    }

    /// The locator for an arm's inventory and its test sources.
    public init(entries: [InventoryEntry], sources: [SourceFile], fileIDs: FileIDIndex = .empty) {
        var spans: [String: [LineSpan]] = [:]
        for source in sources {
            let found = SetupSpanFinder.spans(in: source.contents)
            if !found.isEmpty { spans[source.path] = found }
        }
        self.init(entries: entries, setupSpans: spans, fileIDs: fileIDs)
    }

    /// NO-2, E90: `location` with a `#fileID`-spelled path (`<Module>/<File>.swift`) replaced by
    /// the package path of the one file of `key`'s module with that name; any other path,
    /// relative or absolute, is kept. Of several files with the name it is the test's own, or the one that
    /// declares an assertion helper the test folds: the test ran, and Swift compiles only one of them.
    public func resolved(_ location: IssueLocation, test key: TestKey) -> IssueLocation {
        fileIDs.resolved(location, module: key.module, compiled: compiledFiles(for: key))
    }

    /// E90: `file`, a test's declaring file as a runner spelled it, as a package path.
    public func resolved(file: String, test key: TestKey) -> String {
        fileIDs.packagePath(file, module: key.module, compiled: compiledFiles(for: key))
    }

    /// E90: the file that declares `key` and those of the helpers it folds; none when several files declare it, since
    /// only one of them may be compiled.
    private func compiledFiles(for key: TestKey) -> Set<String> {
        let files = declaringFiles[Identity(key)] ?? []
        return files.count == 1 ? files.union((helperSpans[Identity(key)] ?? []).map(\.file)) : []
    }

    /// E90: the files an unresolved `#fileID`-spelled `path` can be for the test `key`, when each of them declares the
    /// test: whichever was compiled, the path is the test's own file. `path` alone otherwise.
    private func possibleFiles(_ path: String, test key: TestKey) -> Set<String> {
        let declaring = declaringFiles[Identity(key)] ?? []
        let isOwnFile = !declaring.isEmpty && declaring.isSubset(of: fileIDs.files(named: path, module: key.module))
        return isOwnFile ? declaring : [path]
    }

    /// Whether `path` is, or names, a Swift file of a test target (E127).
    func isTestFile(_ path: String, test key: TestKey) -> Bool {
        fileIDs.isTestFile(path, module: key.module) || declaringFiles[Identity(key)]?.contains(path) == true
    }

    /// Whether the inventory has the test declared in `file`.
    public func knows(_ key: TestKey, file: String) -> Bool {
        testSpans[Self.place(key, file: file)] != nil
    }

    /// NO-2: where the inventory declares `key`, as the first line of its span: the location a
    /// FAIL cell carries when its runner gave none. Without `file` (XCTest's console names no
    /// declaring file) the key's ID-3 tie-breaker file is used, else the one file that declares
    /// it; a key declared in several files, or more than once in one, gives `nil` rather than a guess.
    public func declaration(of key: TestKey, file: String?) -> IssueLocation? {
        if let declaring = file ?? key.tieBreakerFile {
            guard let spans = testSpans[Self.place(key, file: declaring)], spans.count == 1 else {
                return nil
            }
            return IssueLocation(path: declaring, line: spans[0].start)
        }
        let found = testSpans.filter { place, _ in
            place.module == key.module && place.suitePath == key.suitePath && place.name == key.name
        }
        guard found.count == 1, let (place, spans) = found.first, spans.count == 1 else {
            return nil
        }
        return IssueLocation(path: place.file, line: spans[0].start)
    }

    /// A test's place, ignoring any tie-breaker already on its key (ID-3).
    private static func place(_ key: TestKey, file: String) -> Place {
        Place(module: key.module, suitePath: key.suitePath, name: key.name, file: file)
    }

    /// The site of a failure at `location` for the test `key` declared in `file`.
    /// A `#fileID`-spelled `location` or `file` is read as the package path it names (E90). When that is one of several
    /// files that each declare the test, the site is the one the line has in all of them, else `outside`.
    public func site(of location: IssueLocation?, test key: TestKey, file: String?) -> FailureSite {
        guard let place = location.map({ resolved($0, test: key) }) else {
            return .outside
        }
        let declaring = file.map { resolved(file: $0, test: key) }
        let sites = possibleFiles(place.path, test: key).map { path in
            site(line: place.line, in: path, isTestFile: path != place.path || declaring == path, test: key)
        }
        return Set(sites).count == 1 ? sites[0] : .outside
    }

    /// The site of `line` in the file at `path`, which declares the test when `isTestFile`.
    private func site(line: Int, in path: String, isTestFile: Bool, test key: TestKey) -> FailureSite {
        let holdsLine = { (span: LineSpan) in (span.start...span.end).contains(line) }
        if isTestFile, testSpans[Self.place(key, file: path)]?.contains(where: holdsLine) == true {
            return .assertion
        }
        if helperSpans[Identity(key)]?.contains(where: { $0.file == path && holdsLine($0.span) }) == true {
            return .assertion
        }
        return setupSpans[path]?.contains(where: holdsLine) == true ? .setup : .outside
    }
}
