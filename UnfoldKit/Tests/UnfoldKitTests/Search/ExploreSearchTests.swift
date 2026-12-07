import Foundation
import NaturalLanguage
import SwiftData
import Testing
@testable import UnfoldKit

/// How Explore search follows the journal (#66): the index is synced at
/// launch and after transcription, re-transcription and deletion (the
/// journal first, then the index); results are the person's own words, read
/// through the resolver; and nothing that goes wrong with search touches
/// recording or the journal.
@Suite("Explore search", .serialized)
struct ExploreSearchTests {
    static let beeswax = "Sanded the drawer fronts today. Then I waxed them with beeswax. The whole flat smells of it."
    static let allotment = "Starting at the allotment this morning. Planted broad beans along the fence."
    static let corrected = "Started at the community garden plot this morning. Planted broad beans along the fence."

    static func journal(_ transcripts: [String]) throws -> (Journal, FakeTranscriber) {
        try makeJournal(transcriber: FakeTranscriber(transcripts.map { .success($0) }))
    }

    @Test("At launch, every transcribed entry is indexed, and the index says when it's ready")
    func launchSyncIndexesTheJournal() async throws {
        let (journal, _) = try Self.journal([Self.beeswax, Self.allotment])
        _ = try makeSavedEntry(in: journal)
        _ = try makeSavedEntry(in: journal)
        await journal.processPending()
        // A failed entry has no transcript to search.
        let failed = try makeSavedEntry(in: journal)
        failed.status = .failed

        let search = ExploreSearch(journal: journal, engine: SearchEngine(location: nil))
        #expect(search.indexState == .notStarted)
        search.syncAll()
        await search.idle()
        #expect(search.indexState == .ready)
        #expect(try await search.search("beeswax", scope: .allTime, reranked: false).results.count == 1)
        #expect(try await search.search("broad beans", scope: .allTime, reranked: false).results.count == 1)
    }

    @Test("A new transcription becomes searchable, with its own words, timings and date")
    func transcriptionIsIndexed() async throws {
        let (journal, _) = try Self.journal([Self.beeswax])
        let search = ExploreSearch(journal: journal, engine: SearchEngine(location: nil))
        search.syncAll()
        await search.idle()
        let entry = try makeSavedEntry(in: journal, at: SearchEngineTests.date(2025, 3, 4))
        await journal.processPending()
        await search.idle()

        let results = try await search.search("waxed beeswax", scope: .allTime, reranked: false)
        let result = try #require(results.results.first)
        #expect(result.entryID == entry.id)
        #expect(result.recordedAt == entry.createdAt)
        #expect(result.duration == entry.duration)
        // The words are the transcript's own, at the range the result points to.
        #expect(QuoteLocator(Self.beeswax).substring(result.range) == result.text)
        #expect(Self.beeswax.contains(result.text))
        // It plays from the passage's first word.
        let firstWord = try #require(entry.wordTimeline.words.first { $0.range.location >= result.range.location })
        #expect(result.audioStart == firstWord.start)
        #expect(result.matches.map { String(result.text[$0]) } == ["waxed", "beeswax"])
        #expect(results.reranked == false)
    }

    @Test("Re-transcription replaces an entry's words in the index and scrubs the old ones from the file")
    func retranscriptionIsIndexed() async throws {
        let url = try RetrievalIndexTests.temporaryFile()
        let (journal, _) = try Self.journal([Self.allotment, Self.corrected])
        let search = ExploreSearch(journal: journal, engine: SearchEngine(location: url))
        let entry = try makeSavedEntry(in: journal)
        await journal.processPending()
        await search.idle()
        #expect(try await search.search("allotment", scope: .allTime, reranked: false).results.count == 1)

        await journal.retranscribe(entry)
        await search.idle()
        #expect(entry.transcript == Self.corrected)
        #expect(try await search.search("allotment", scope: .allTime, reranked: false).results.isEmpty)
        #expect(try await search.search("community garden", scope: .allTime, reranked: false).results.first?.entryID == entry.id)
        #expect(try !RetrievalSafetyTests.contains(url.deletingLastPathComponent(), "allot"))
    }

    @Test("Deleting an entry deletes it from the journal first, then from the index, and scrubs its words")
    func deletionReachesTheIndexAfterTheJournal() async throws {
        let url = try RetrievalIndexTests.temporaryFile()
        let (journal, _) = try Self.journal(["Rafa says Quillfeather is the best bakery on the coast."])
        let search = ExploreSearch(journal: journal, engine: SearchEngine(location: url))
        let entry = try makeSavedEntry(in: journal)
        await journal.processPending()
        await search.idle()
        #expect(try await search.search("Quillfeather", scope: .allTime, reranked: false).results.count == 1)

        let id = entry.id
        var goneFromJournalFirst: Bool?
        let indexHook = journal.onEntryDeleted
        journal.onEntryDeleted = { deleted in
            goneFromJournalFirst = (try? journal.context.fetchCount(FetchDescriptor<Entry>(predicate: #Predicate { $0.id == id }))) == 0
            indexHook?(deleted)
        }
        try journal.delete(entry)
        await search.idle()
        #expect(goneFromJournalFirst == true)
        #expect(try await search.search("Quillfeather", scope: .allTime, reranked: false).results.isEmpty)
        for word in ["Quillfeather", "quillfeath"] {
            #expect(try !RetrievalSafetyTests.contains(url.deletingLastPathComponent(), word), "\(word) survived the delete")
        }
    }

    @Test("Even after search has become unavailable, a deletion that can't reach the index leaves none of its words in the index's files")
    func failedRemovalAfterRepeatedFailuresScrubsTheFiles() async throws {
        let url = try RetrievalIndexTests.temporaryFile()
        let (journal, _) = try Self.journal(["Rafa says Quillfeather is the best bakery on the coast."])
        let engine = SearchEngine(location: url)
        let search = ExploreSearch(journal: journal, engine: engine)

        // Writes keep failing, as on a full disk, until search gives up.
        await engine.setFailWrites(true)
        search.syncAll()
        await search.idle()
        #expect(search.indexState == .unavailable)

        // Writes work again for a while: a new transcription reaches the file.
        await engine.setFailWrites(false)
        let entry = try makeSavedEntry(in: journal)
        await journal.processPending()
        await search.idle()
        #expect(try RetrievalSafetyTests.contains(url.deletingLastPathComponent(), "Quillfeather"))

        // Then the removal fails.
        await engine.setFailWrites(true)
        try journal.delete(entry)
        await search.idle()
        for word in ["Quillfeather", "quillfeath"] {
            #expect(try !RetrievalSafetyTests.contains(url.deletingLastPathComponent(), word), "\(word) survived the failed removal")
        }
    }

    @Test("A result the index hasn't caught up with isn't shown, and the entry is re-indexed")
    func staleResultsAreLeftOutAndHealed() async throws {
        let (journal, _) = try Self.journal([Self.allotment])
        let search = ExploreSearch(journal: journal, engine: SearchEngine(location: nil))
        let entry = try makeSavedEntry(in: journal)
        await journal.processPending()
        await search.idle()

        // The transcript changes without the index hearing about it.
        entry.transcript = Self.corrected
        try journal.context.save()
        #expect(try await search.search("allotment", scope: .allTime, reranked: false).results.isEmpty)
        await search.idle()
        #expect(try await search.search("community garden", scope: .allTime, reranked: false).results.first?.entryID == entry.id)
    }

    @Test("The scope chip filters; a date in the question moves entries up, is named, and hides nothing")
    func scopeAndQuestionDates() async throws {
        let (journal, _) = try Self.journal(["Planted garlic in the garden.", "The garden flooded again.", "Sold the garden bench."])
        for year in [2022, 2023, 2024] { _ = try makeSavedEntry(in: journal, at: SearchEngineTests.date(year, 6, 1)) }
        await journal.processPending()
        let search = ExploreSearch(journal: journal, engine: SearchEngine(location: nil))
        search.syncAll()
        await search.idle()
        let now = SearchEngineTests.date(2026, 12, 7)
        let utc = SearchEngineTests.utc

        let scoped = try await search.search("garden", scope: .year(2023), reranked: false, now: now, calendar: utc)
        #expect(scoped.results.map(\.text) == ["The garden flooded again."])
        let dated = try await search.search("garden in 2022", scope: .allTime, reranked: false, now: now, calendar: utc)
        #expect(dated.results.count == 3)
        #expect(dated.results.first?.text == "Planted garlic in the garden.")
        #expect(dated.results.first?.inNamedPeriod == true)
        #expect(dated.namedPeriods == ["2022"])
    }

    @Test("Without Apple's language files, search says it's matching words and still finds them")
    func wordsOnlyFallback() async throws {
        let (journal, _) = try Self.journal([Self.beeswax])
        let search = ExploreSearch(journal: journal, engine: SearchEngine(location: nil))
        _ = try makeSavedEntry(in: journal)
        await journal.processPending()
        await search.idle()
        #expect(search.meaning == .notChecked)
        await search.prepareMeaning(language: nil)
        #expect(search.meaning == .wordsOnly(.language))
        let results = try await search.search("beeswax", scope: .allTime, reranked: true)
        #expect(results.reranked == false)
        #expect(results.results.count == 1)
    }

    @Test("With the embedding ready, a search can be re-ranked")
    func meaningReady() async throws {
        let (journal, _) = try Self.journal([Self.beeswax])
        let search = ExploreSearch(journal: journal, engine: SearchEngine(location: nil, reranker: WordHashEmbedder()))
        _ = try makeSavedEntry(in: journal)
        await journal.processPending()
        await search.idle()
        await search.prepareMeaning(language: .english)
        #expect(search.meaning == .ready)
        #expect(try await search.search("beeswax", scope: .allTime, reranked: true).reranked)
    }

    @Test("The embedding's language follows the journal's transcription language")
    func languageFromLocale() {
        #expect(ExploreSearch.language(for: Locale(identifier: "en_GB")) == .english)
        #expect(ExploreSearch.language(for: Locale(identifier: "fr_FR")) == .french)
    }

    @Test("A search index that can't be opened leaves recording, transcription and the journal untouched")
    func indexFailureNeverTouchesRecording() async throws {
        // The index's folder is a file, so the index can never be opened or rebuilt.
        let blocker = try RetrievalIndexTests.temporaryFile()
        try Data("not a folder".utf8).write(to: blocker)
        let (journal, _) = try Self.journal([Self.beeswax, Self.allotment])
        let search = ExploreSearch(journal: journal, engine: SearchEngine(location: blocker.appendingPathComponent("Index.sqlite")))

        let first = try makeSavedEntry(in: journal)
        await journal.processPending()
        search.syncAll()
        await search.idle()
        #expect(search.indexState == .unavailable)
        let stored = (first.transcript, first.wordTimingsData, first.statusRaw, first.summaryStatusRaw)

        let second = try makeSavedEntry(in: journal)
        await journal.processPending()
        await search.idle()
        #expect(second.status == .transcribed)
        #expect(second.transcript == Self.allotment)
        #expect(journal.audio.fileExists(first.audioFileName) && journal.audio.fileExists(second.audioFileName))
        #expect((first.transcript, first.wordTimingsData, first.statusRaw, first.summaryStatusRaw) == stored)
        #expect(journal.context.hasChanges == false)
        try journal.delete(second)
        await search.idle()
        #expect(try journal.context.fetchCount(FetchDescriptor<Entry>()) == 1)
        await #expect(throws: (any Error).self) { try await search.search("beeswax", scope: .allTime, reranked: false) }
    }
}

@Suite("Search scope")
struct SearchScopeTests {
    let utc = SearchEngineTests.utc
    let now = SearchEngineTests.date(2026, 12, 7)

    @Test("Each scope covers the dates it names")
    func intervals() throws {
        let thisYear = try #require(SearchScope.thisYear.interval(now: now, calendar: utc))
        #expect(thisYear.contains(SearchEngineTests.date(2026, 1, 1)) && !thisYear.contains(SearchEngineTests.date(2025, 12, 31)))
        let last12 = try #require(SearchScope.last12Months.interval(now: now, calendar: utc))
        #expect(last12.contains(SearchEngineTests.date(2025, 12, 8)) && !last12.contains(SearchEngineTests.date(2025, 12, 6)))
        let year = try #require(SearchScope.year(2023).interval(now: now, calendar: utc))
        #expect(year.contains(SearchEngineTests.date(2023, 6, 1)) && !year.contains(SearchEngineTests.date(2024, 1, 1)))
        #expect(SearchScope.allTime.interval(now: now, calendar: utc) == nil)

        // Chosen dates include the whole last day, in either order.
        let from = SearchEngineTests.date(2023, 3, 3), to = SearchEngineTests.date(2023, 6, 9)
        let chosen = try #require(SearchScope.dates(from: to, to: from).interval(now: now, calendar: utc))
        #expect(chosen.contains(utc.date(from: DateComponents(year: 2023, month: 6, day: 9, hour: 23, minute: 59))!))
        #expect(!chosen.contains(utc.date(from: DateComponents(year: 2023, month: 6, day: 10))!))
        #expect(chosen.contains(utc.date(from: DateComponents(year: 2023, month: 3, day: 3))!))
    }

    @Test("The scope sheet offers all time, this year, the last 12 months and each earlier year with entries")
    func choices() {
        let dates = [2022, 2023, 2023, 2026].map { SearchEngineTests.date($0, 5, 1) }
        #expect(SearchScope.choices(for: dates, now: now, calendar: utc) == [.allTime, .thisYear, .last12Months, .year(2023), .year(2022)])
        #expect(SearchScope.year(2023).count(of: dates, now: now, calendar: utc) == 2)
        #expect(SearchScope.allTime.count(of: dates, now: now, calendar: utc) == 4)
        #expect(SearchScope.year(2023).title() == "2023")
    }
}
