import Foundation
import TDReviewCore
@testable import TDReviewCorpus
import Testing

/// The draw's refusals and recoveries: unreachable repositories, interrupted and failed draws, names,
/// open windows and the frozen frame.
extension CorpusOperationsTests {
    @Test("A selected repository GitHub no longer resolves is drawn with 0 available and its reason, and replays")
    func unreachableRepository() throws {
        let (directory, host) = try framed(special: ["beta/two": { try CorpusFixtures.notFoundPage() }])
        defer { directory.remove() }
        let store = directory.store
        let draw = try CorpusOperations.makeDraw(
            DrawRequest(name: "m1", split: .evaluation, repos: 3, perRepo: 2),
            host: host, store: store, identity: CorpusFixtures.identity
        )
        let gone = try #require(draw.repos.first { $0.nameWithOwner == "beta/two" })
        #expect(draw.repos.count == 3)
        #expect(gone.unavailable == .notFound)
        #expect(gone.prsAvailable == 0 && gone.prsDrawn == 0)
        #expect(draw.repos.filter { $0.unavailable == nil }.allSatisfy { $0.prsDrawn == 2 })
        #expect(draw.prs.allSatisfy { $0.inclusion.reposDrawn == 3 })
        #expect(try store.readPullRequests(databaseId: gone.databaseId)?.unavailable == .notFound)
        #expect(try CorpusOperations.replayDraw("m1", store: store).matches)
        #expect(CommandSummary.draw(draw, store: store).first == "unavailable: beta/two (2), not-found; drawn with 0 "
            + "pull requests available")
    }

    @Test("A selected repository whose name now resolves to another databaseId is drawn as identity-changed")
    func identityChangedRepository() throws {
        let other = { try CorpusFixtures.page(databaseId: 777, nodes: [CorpusFixtures.pullRequestNode(1)]) }
        let (directory, host) = try framed(special: ["beta/two": other])
        defer { directory.remove() }
        let draw = try CorpusOperations.makeDraw(
            DrawRequest(name: "m1", split: .evaluation, repos: 3, perRepo: 2),
            host: host, store: directory.store, identity: CorpusFixtures.identity
        )
        #expect(draw.repos.first { $0.nameWithOwner == "beta/two" }?.unavailable == .identityChanged)
        #expect(try CorpusOperations.replayDraw("m1", store: directory.store).matches)
    }

    @Test("A selected repository GitHub now blocks (FORBIDDEN) is drawn as inaccessible with 0 available")
    func inaccessibleRepository() throws {
        let (directory, host) = try framed(special: ["beta/two": { try CorpusFixtures.forbiddenPage() }])
        defer { directory.remove() }
        let store = directory.store
        let draw = try CorpusOperations.makeDraw(
            DrawRequest(name: "m1", split: .evaluation, repos: 3, perRepo: 2),
            host: host, store: store, identity: CorpusFixtures.identity
        )
        let blocked = try #require(draw.repos.first { $0.nameWithOwner == "beta/two" })
        #expect(draw.repos.count == 3)
        #expect(blocked.unavailable == .inaccessible)
        #expect(blocked.prsAvailable == 0 && blocked.prsDrawn == 0)
        #expect(try store.readPullRequests(databaseId: blocked.databaseId)?.unavailable == .inaccessible)
        #expect(try CorpusOperations.replayDraw("m1", store: store).matches)
    }

    @Test("Any other GraphQL error still stops the draw, writing no ledger entry and no file for that repository")
    func otherErrorStopsTheDraw() throws {
        let failing = { try CorpusFixtures.json(["errors": [["message": "boom", "type": "INTERNAL"]]]) }
        let (directory, host) = try framed(special: ["beta/two": failing])
        defer { directory.remove() }
        #expect(throws: CorpusError.self) {
            try CorpusOperations.makeDraw(
                DrawRequest(name: "m1", split: .evaluation, repos: 3, perRepo: 2),
                host: host, store: directory.store, identity: CorpusFixtures.identity
            )
        }
        #expect(try directory.store.readPullRequests(databaseId: 2) == nil)
        #expect(try directory.store.readLedger().draws.isEmpty)
        #expect(!directory.store.exists(directory.store.drawDirectory("m1")))
    }

    @Test("A draw directory without a ledger entry is refused by name, and screen, sheet and fetch refuse it")
    func orphanDraw() throws {
        let (directory, host) = try framed()
        defer { directory.remove() }
        let store = directory.store
        try store.writeDraw(ScreenFixtures.draw("t1", prs: [ScreenFixtures.drawn(1, merge: "m")]))
        #expect {
            try CorpusOperations.makeDraw(
                DrawRequest(name: "t1", split: .evaluation, repos: 1, perRepo: 1),
                host: host, store: store, identity: CorpusFixtures.identity
            )
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("draws/t1 exists without a ledger entry")
        }
        let missing = CorpusError.missingInput("the ledger has no draw named t1")
        #expect(throws: missing) { try CorpusOperations.regenerateSheet("t1", store: store) }
        #expect(throws: missing) {
            try CorpusOperations.screenDraw(
                "t1", clones: directory.url, store: store, identity: CorpusFixtures.identity
            )
        }
        #expect(throws: missing) {
            try CorpusOperations.fetchDraw("t1", clones: directory.url.appendingPathComponent("clones"), store: store)
        }
        #expect(!store.exists(store.drawFile("t1", "sheet.tsv")))
    }

    @Test("A draw whose files cannot be written restores the ledger and leaves no draw directory")
    func failedDrawWrite() throws {
        let (directory, host) = try framed()
        defer { directory.remove() }
        let store = directory.store
        try Data("not a directory\n".utf8).write(to: store.drawsDirectory)
        #expect(throws: (any Error).self) {
            try CorpusOperations.makeDraw(
                DrawRequest(name: "m1", split: .evaluation, repos: 1, perRepo: 1),
                host: host, store: store, identity: CorpusFixtures.identity
            )
        }
        #expect(!store.exists(store.ledgerURL))
        try FileManager.default.removeItem(at: store.drawsDirectory)
        try CorpusOperations.makeDraw(
            DrawRequest(name: "m1", split: .evaluation, repos: 1, perRepo: 1),
            host: host, store: store, identity: CorpusFixtures.identity
        )
        let ledger = try store.read(store.ledgerURL)
        let blocked = store.drawDirectory("m2")
        try FileManager.default.createSymbolicLink(
            atPath: blocked.path, withDestinationPath: "/nonexistent/td-review-corpus-blocked"
        )
        #expect(throws: (any Error).self) {
            try CorpusOperations.makeDraw(
                DrawRequest(name: "m2", split: .evaluation, repos: 1, perRepo: 1),
                host: host, store: store, identity: CorpusFixtures.identity
            )
        }
        #expect(try store.read(store.ledgerURL) == ledger)
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: blocked.path)) == nil)
    }

    @Test("A --draw name outside draws/ is refused before anything is read or written")
    func drawNameOutsideDraws() throws {
        let (directory, _) = try framed()
        defer { directory.remove() }
        let store = directory.store
        let outside = directory.url.appendingPathComponent("x", isDirectory: true)
        try store.writeJSON(ScreenFixtures.draw("x", prs: []), to: outside.appendingPathComponent("draw.json"))
        #expect(throws: CorpusError.self) { try CorpusOperations.regenerateSheet("../x", store: store) }
        #expect(throws: CorpusError.self) {
            try CorpusOperations.screenDraw(
                "../x", clones: directory.url, store: store, identity: CorpusFixtures.identity
            )
        }
        #expect(throws: CorpusError.self) { try store.readDraw("../x") }
        #expect(!FileManager.default.fileExists(atPath: outside.appendingPathComponent("sheet.tsv").path))
        #expect(!FileManager.default.fileExists(atPath: outside.appendingPathComponent("screen.json").path))
    }

    @Test("A window that has not closed is refused: the frame on as_of, and a draw's fetch before the day after")
    func openWindow() throws {
        let directory = try CorpusTemporaryDirectory(contamination: ["gamma/three"])
        defer { directory.remove() }
        let host = Self.host()
        let asOf = CorpusFixtures.asOf
        #expect {
            try CorpusOperations.buildFrame(
                FrameRequest(asOf: asOf, tuningPermille: 0, today: asOf),
                host: host, store: directory.store, identity: CorpusFixtures.identity
            )
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("--as-of must be a past day")
        }
        #expect(!directory.store.exists(directory.store.frameURL))
        try CorpusOperations.buildFrame(
            FrameRequest(asOf: asOf, tuningPermille: 0, today: asOf.adding(days: 1)),
            host: host, store: directory.store, identity: CorpusFixtures.identity
        )
        #expect(throws: CorpusError.self) {
            try CorpusOperations.makeDraw(
                DrawRequest(name: "m1", split: .evaluation, repos: 1, perRepo: 1, today: asOf),
                host: host, store: directory.store, identity: CorpusFixtures.identity
            )
        }
        #expect(try directory.store.readLedger().draws.isEmpty)
        try CorpusOperations.makeDraw(
            DrawRequest(name: "m1", split: .evaluation, repos: 1, perRepo: 1, today: asOf.adding(days: 1)),
            host: host, store: directory.store, identity: CorpusFixtures.identity
        )
    }

    @Test("A frame changed after a draw is refused by the next draw and reported by the first draw's replay")
    func frozenFrame() throws {
        let (directory, host) = try framed()
        defer { directory.remove() }
        let store = directory.store
        try CorpusOperations.makeDraw(
            DrawRequest(name: "t1", split: .evaluation, repos: 1, perRepo: 1),
            host: host, store: store, identity: CorpusFixtures.identity
        )
        let first = try #require(try store.readLedger().draws.first)
        #expect(try store.readDraw("t1").frameSha256 == first.frameSha256)
        #expect(first.frameSha256 == (try store.readCorpusFrame().digest()))
        var repos = try store.readFrameRepos()
        let moved = try #require(repos.firstIndex { $0.split == .evaluation })
        repos[moved].split = .tuning
        try store.writeJSONLines(repos, to: store.frameReposURL)

        #expect {
            try CorpusOperations.makeDraw(
                DrawRequest(name: "t2", split: .tuning, repos: 2, perRepo: 1),
                host: host, store: store, identity: CorpusFixtures.identity
            )
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("the frame differs from the one draw t1 used")
        }
        let replay = try CorpusOperations.replayDraw("t1", store: store)
        #expect(!replay.frameMatches)
        #expect(!replay.matches)
    }

    @Test("A changed frame that selects an unfetched repository or another window replays as a changed frame")
    func frozenFrameUnrecomputable() throws {
        let (directory, host) = try framed()
        defer { directory.remove() }
        let store = directory.store
        try CorpusOperations.makeDraw(
            DrawRequest(name: "t1", split: .evaluation, repos: 1, perRepo: 1),
            host: host, store: store, identity: CorpusFixtures.identity
        )
        let original = try store.readFrameRepos()
        let moved = original.map { repo -> FrameRepo in
            var repo = repo
            if repo.status == .eligible {
                repo.split = repo.nameWithOwner == "gamma/three" ? .evaluation : .tuning
            }
            return repo
        }
        try store.writeJSONLines(moved, to: store.frameReposURL)
        let unfetched = try CorpusOperations.replayDraw("t1", store: store)
        #expect(!unfetched.frameMatches && !unfetched.matches)
        #expect(unfetched.recomputeError?.contains("has not been fetched (offline)") == true)
        let lines = CommandSummary.replay(unfetched, recorded: try store.read(store.drawFile("t1", "draw.json")))
        #expect(lines.count == 2)
        #expect(lines[0].contains("the frame differs"))
        #expect(lines[1].contains("cannot be recomputed under the current frame"))

        try store.writeJSONLines(original, to: store.frameReposURL)
        var header = try store.readFrame()
        header.windowEnd = header.windowEnd.adding(days: -1)
        try store.writeJSON(header, to: store.frameURL)
        let window = try CorpusOperations.replayDraw("t1", store: store)
        #expect(!window.frameMatches && !window.matches)
        #expect(window.recomputeError?.contains("another window") == true)
    }

    @Test("A ledger changed while a draw fetched (a build opened a draw) refuses the draw and is left as it is")
    func ledgerChangedWhileDrawing() throws {
        let (directory, host) = try framed()
        defer { directory.remove() }
        let store = directory.store
        try CorpusOperations.makeDraw(
            DrawRequest(name: "e1", split: .evaluation, repos: 3, perRepo: 1),
            host: host, store: store, identity: CorpusFixtures.identity
        )
        let openDuringFetch: () throws -> Data = {
            let opened = try store.readLedger().opening("e1", revidCommit: "abc", tdReviewBinary: "def")
            try store.writeLedger(opened)
            return try Self.pullRequestPage(for: Self.coordinates("gamma/three"))
        }
        let opening = Self.host(special: ["gamma/three": openDuringFetch])
        #expect {
            try CorpusOperations.makeDraw(
                DrawRequest(name: "t1", split: .tuning, repos: 1, perRepo: 1),
                host: opening, store: store, identity: CorpusFixtures.identity
            )
        } throws: { error in
            guard case CorpusError.refusal(let message) = error else {
                return false
            }
            return message.contains("ledger.json changed while drawing t1")
        }
        let ledger = try store.readLedger()
        #expect(ledger.draws.map(\.name) == ["e1"])
        #expect(ledger.draws[0].opened && ledger.draws[0].openedRevidBinary == "def")
        #expect(!store.exists(store.drawDirectory("t1")))
        try CorpusOperations.makeDraw(
            DrawRequest(name: "t1", split: .tuning, repos: 1, perRepo: 1),
            host: nil, store: store, identity: CorpusFixtures.identity
        )
        #expect(try store.readLedger().draws.map(\.name) == ["e1", "t1"])
        #expect(try store.readLedger().draws[0].opened)
    }
}
