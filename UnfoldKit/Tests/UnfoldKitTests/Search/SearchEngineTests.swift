import Foundation
import SQLite3
import Testing
@testable import UnfoldKit

/// Explore search's engine (#66): the index file's lifecycle in Caches,
/// full syncs that let deletions and searches in between, the scope filter,
/// dates that move entries up without hiding any, and keyword search when
/// searching by meaning isn't available. The engine's deletion and
/// interruption guarantees are in `RetrievalSafetyTests`.
@Suite("Search engine", .serialized)
struct SearchEngineTests {
    static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    /// Fictional entries, each with a word only it says ("marker7").
    static func sources(_ count: Int) -> [IndexSource] {
        (0..<count).map { index in
            let text = "Walked to the harbour before work. Counted boats, marker\(index), and the gulls were loud."
            return IndexSource(
                id: UUID(), recordedAt: date(2024, 1, 1).addingTimeInterval(Double(index) * 86_400),
                transcript: text, timingsData: try? JSONEncoder().encode(evenlyTimed(text).words)
            )
        }
    }

    static func search(_ engine: SearchEngine, _ question: String, scope: DateInterval? = nil, rerank: Bool = false) async throws -> SearchOutcome {
        try await engine.search(question, scope: scope, rerank: rerank, limit: 25, now: date(2026, 12, 7), calendar: utc)
    }

    // MARK: Lifecycle

    @Test("The index lives in Caches/Search and survives a relaunch without rebuilding")
    func indexPersistsAcrossLaunches() async throws {
        let caches = try RetrievalIndexTests.temporaryFile().deletingLastPathComponent()
        let url = try SearchEngine.location(inCaches: caches)
        #expect(url.deletingLastPathComponent().lastPathComponent == "Search")
        #expect(url.lastPathComponent == "Index.sqlite")

        let sources = Self.sources(3)
        #expect(try await SearchEngine(location: url).sync(sources).added == 3)
        let relaunched = SearchEngine(location: url)
        let report = try await relaunched.sync(sources)
        #expect(report.added == 0 && report.unchanged == 3)
        #expect(try await Self.search(relaunched, "marker1").hits.first?.entry == sources[1].id.uuidString)
    }

    @Test("An unreadable index file, or one from another version, is rebuilt from the journal")
    func unreadableOrOldIndexIsRebuilt() async throws {
        let url = try RetrievalIndexTests.temporaryFile()
        try Data(repeating: 0x2A, count: 4_096).write(to: url)
        let sources = Self.sources(3)
        #expect(try await SearchEngine(location: url).sync(sources).added == 3)

        // Another version's layout: the file is replaced, not misread.
        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        #expect(sqlite3_exec(db, "PRAGMA user_version = 99", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)
        #expect(throws: IndexError.self) { try RetrievalIndex(url: url, embedder: nil) }
        let rebuilt = SearchEngine(location: url)
        #expect(try await rebuilt.indexedEntryCount == 0)
        #expect(try await rebuilt.sync(sources).added == 3)
    }

    @Test("A full sync reports progress in batches and indexes everything")
    func fullSyncReportsProgress() async throws {
        let engine = SearchEngine(location: nil)
        let sources = Self.sources(60)
        let steps = Steps()
        let report = try await engine.sync(sources) { done, total in await steps.add(done, total) }
        #expect(report.added == 60)
        let recorded = await steps.values
        #expect(recorded.first.map { $0 == (0, 60) } == true)
        #expect(recorded.last.map { $0 == (60, 60) } == true)
        #expect(recorded.count == 4, "0, 25, 50, 60")
        // Nothing to do the second time: no progress to show.
        let again = Steps()
        #expect(try await engine.sync(sources) { done, total in await again.add(done, total) }.unchanged == 60)
        #expect(await again.values.map(\.1) == [0])
    }

    @Test("Deleting an entry in the middle of a full sync isn't undone by the sync")
    func deletionDuringSyncSticks() async throws {
        let url = try RetrievalIndexTests.temporaryFile()
        let engine = SearchEngine(location: url)
        let sources = Self.sources(60)
        let late = sources[55]
        // The person deletes entry 55 (already gone from the journal) while the
        // sync still holds the snapshot taken before.
        try await engine.sync(sources) { done, _ in
            if done == 25 { try? await engine.remove(late.id) }
        }
        #expect(try await Self.search(engine, "marker55").hits.isEmpty)
        #expect(try await engine.indexedEntryCount == 59)
        #expect(try !RetrievalSafetyTests.contains(url.deletingLastPathComponent(), "marker55"))
    }

    @Test("Searching while a full sync runs finds what's indexed so far")
    func searchDuringSync() async throws {
        let engine = SearchEngine(location: nil)
        let sources = Self.sources(60)
        let found = Steps()
        try await engine.sync(sources) { done, _ in
            if done == 25, let hits = try? await Self.search(engine, "marker3").hits { await found.add(hits.count, 0) }
        }
        #expect(await found.values.map(\.0) == [1])
    }

    // MARK: Scope and dates

    static let yearly: [IndexSource] = [(2022, "Planted garlic in the garden."), (2023, "The garden flooded again."), (2024, "Sold the garden bench.")]
        .map { year, text in IndexSource(id: UUID(), recordedAt: date(year, 6, 1), transcript: text, timingsData: nil) }

    @Test("The scope the person chooses is a filter: entries outside it aren't searched")
    func scopeFilters() async throws {
        let engine = SearchEngine(location: nil)
        try await engine.sync(Self.yearly)
        let year2023 = SearchScope.year(2023).interval(calendar: Self.utc)
        let hits = try await Self.search(engine, "garden", scope: year2023).hits
        #expect(hits.map(\.entry) == [Self.yearly[1].id.uuidString])
        // A date in the question can't reach outside the scope.
        let outside = try await Self.search(engine, "garden in 2022", scope: year2023)
        #expect(outside.hits.map(\.entry) == [Self.yearly[1].id.uuidString])
        #expect(outside.namedPeriods.isEmpty)
    }

    @Test("A date in the question moves that period's entries up, is reported, and hides nothing")
    func questionDatesBoost() async throws {
        let engine = SearchEngine(location: nil)
        try await engine.sync(Self.yearly)
        let plain = try await Self.search(engine, "garden").hits.map(\.entry)
        let dated = try await Self.search(engine, "garden in 2023")
        #expect(dated.hits.first?.entry == Self.yearly[1].id.uuidString)
        #expect(dated.hits.first?.inNamedPeriod == true)
        #expect(Set(dated.hits.map(\.entry)) == Set(plain))
        #expect(dated.namedPeriods.map(\.phrase) == ["2023"])
        // A period without recordings is about an event: nothing moves, nothing is reported.
        #expect(try await Self.search(engine, "garden in 2019").namedPeriods.isEmpty)
    }

    @Test("An entry from the named period with no matching word is shown by its first passage")
    func periodOnlyEntriesHavePassages() async throws {
        let engine = SearchEngine(location: nil)
        try await engine.sync(Self.yearly)
        let hits = try await Self.search(engine, "flooded in 2022").hits
        // The 2023 entry matches "flooded"; the 2022 entry is only from the named period, and comes after the matches.
        #expect(hits.map(\.entry) == [Self.yearly[1].id.uuidString, Self.yearly[0].id.uuidString])
        #expect(hits.allSatisfy { !$0.passages.isEmpty })
    }

    // MARK: Without searching by meaning

    @Test("Without the embedding, search still finds words and dates, and says it didn't re-rank")
    func fallsBackToKeywords() async throws {
        let engine = SearchEngine(location: nil)
        try await engine.sync(Self.yearly)
        #expect(await engine.prepareMeaning(language: nil) == .wordsOnly(.language))
        #expect(await engine.prepareMeaning(language: .init(rawValue: "zz-unsupported")) == .wordsOnly(.language))
        let outcome = try await Self.search(engine, "garden bench", rerank: true)
        #expect(outcome.reranked == false)
        #expect(outcome.hits.first?.entry == Self.yearly[2].id.uuidString)
    }

    @Test("With the embedding ready, the best keyword matches are re-ranked")
    func rerankingWhenReady() async throws {
        let engine = SearchEngine(location: nil, reranker: WordHashEmbedder())
        try await engine.sync(Self.yearly)
        #expect(await engine.prepareMeaning(language: nil) == .ready)
        let outcome = try await Self.search(engine, "garden bench", rerank: true)
        #expect(outcome.reranked)
        #expect(outcome.hits.first?.entry == Self.yearly[2].id.uuidString)
        #expect(try await Self.search(engine, "garden bench").reranked == false)
    }

    @Test("A newer search doesn't wait for re-ranking it replaced: cancelling stops it between passages")
    func rerankingStopsWhenCancelled() async throws {
        let engine = SearchEngine(location: nil, reranker: SlowEmbedder())
        try await engine.sync(Self.sources(40))
        let started = Date.now
        let slow = Task { try await Self.search(engine, "harbour boats", rerank: true) }
        try await Task.sleep(for: .milliseconds(30))
        slow.cancel()
        await #expect(throws: CancellationError.self) { try await slow.value }
        let keyword = try await Self.search(engine, "marker3")
        #expect(keyword.hits.first != nil)
        // Thirty passages at 200 ms each would take 6 s; the margin allows for a slow machine.
        #expect(Date.now.timeIntervalSince(started) < 3.0)
    }

    @Test("A sync whose index was reset while it paused stops and doesn't report success")
    func syncStopsWhenIndexIsReplaced() async throws {
        let url = try RetrievalIndexTests.temporaryFile()
        for resetAt in [0, 3] {
            let engine = SearchEngine(location: url)
            await #expect(throws: SearchEngine.IndexReplaced.self) {
                try await engine.sync(Self.sources(3)) { done, _ in
                    if done == resetAt { try? await engine.reset() }
                }
            }
        }
    }

    // MARK: Highlights

    @Test("Words matching the question are highlighted, including other forms of a word")
    func highlightsMatchingWords() {
        let text = "Started at the allotment. I start early when it's dry."
        let ranges = SearchText.matches(of: SearchText.terms(in: "starting at the allotment"), in: text)
        #expect(ranges.map { String(text[$0]) } == ["Started", "allotment", "start"])
        #expect(SearchText.matches(of: [], in: text).isEmpty)
    }
}

/// Collects progress callbacks from the engine.
actor Steps {
    private(set) var values: [(Int, Int)] = []
    func add(_ done: Int, _ total: Int) { values.append((done, total)) }
}

/// A re-ranker that takes 50 ms per passage, like a slow phone.
nonisolated struct SlowEmbedder: PassageEmbedder {
    let identifier = "slow"
    func vector(for text: String) throws -> [Float] { try WordHashEmbedder().vector(for: text) }
    func tokenVectors(for text: String, contentOnly: Bool) throws -> [[Float]] {
        Thread.sleep(forTimeInterval: 0.2)
        return try WordHashEmbedder().tokenVectors(for: text, contentOnly: contentOnly)
    }
}
