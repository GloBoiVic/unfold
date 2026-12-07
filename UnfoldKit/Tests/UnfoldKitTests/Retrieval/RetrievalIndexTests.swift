import Foundation
import SwiftData
import Testing
@testable import UnfoldKit

/// The search index's promises (issue #50; Explore search's engine since #66): passages keep the person's
/// words and point back at the transcript and audio, the index follows
/// re-transcription and deletion, can be rebuilt, and a broken index never
/// touches recording. Uses a fake embedder, so it runs anywhere in milliseconds.
@Suite("Retrieval prototype", .serialized)
struct RetrievalIndexTests {
    // MARK: Passages

    @Test("Passages are the transcript's own words, in order, covering every word once")
    func passagesKeepOriginalWording() throws {
        let (journal, _) = try MemoryBenchmark.load()
        for entry in journal.entries {
            let passages = PassageChunker.passages(entry: entry.id, transcript: entry.transcript, timings: [], maxWords: 40)
            let locator = QuoteLocator(entry.transcript)
            let words = try passages.flatMap { passage in
                let text = try #require(locator.substring(passage.range), "\(passage.id) isn't real text")
                #expect(text.first?.isWhitespace == false && text.last?.isWhitespace == false)
                let context = try #require(locator.substring(passage.context))
                #expect(context.contains(text), "\(passage.id): context doesn't contain the passage")
                return QuoteLocator.words(in: text).map(\.key)
            }
            #expect(words == QuoteLocator.words(in: entry.transcript).map(\.key), "\(entry.id): passages drop, repeat or reorder words")
            for (earlier, later) in zip(passages, passages.dropFirst()) {
                #expect(earlier.range.end <= later.range.location, "\(entry.id): passages overlap")
            }
        }
    }

    @Test("Passage IDs depend only on the transcript, so a rebuild gives the same IDs")
    func passageIDsAreStable() throws {
        let (journal, _) = try MemoryBenchmark.load()
        let entry = try #require(journal.entry("m032"))
        let first = PassageChunker.passages(entry: entry.id, transcript: entry.transcript, timings: [], maxWords: 40)
        let second = PassageChunker.passages(entry: entry.id, transcript: entry.transcript, timings: [], maxWords: 40)
        #expect(first.map(\.id) == second.map(\.id))
        #expect(Set(first.map(\.id)).count == first.count)
        #expect(first.allSatisfy { $0.id == "m032@\($0.range.location)+\($0.range.length)" })
    }

    @Test("A passage knows when it was spoken, from the first and last word timings")
    func passagesCarryAudioTiming() throws {
        let text = "I sanded the drawer fronts today. Then I waxed them. The kitchen smells of beeswax now and I love it."
        let timed = evenlyTimed(text)
        let passages = PassageChunker.passages(entry: "e1", transcript: text, timings: timed.words, maxWords: 10)
        #expect(passages.count == 2)
        // Words are half a second apart: the first passage holds words 0 to 9.
        #expect(passages[0].audioStart == 0)
        #expect(passages[0].audioEnd == 4.9)
        #expect(passages[1].audioStart == 5)
        let untimed = PassageChunker.passages(entry: "e1", transcript: text, timings: [], maxWords: 10)
        #expect(untimed.allSatisfy { $0.audioStart == nil && $0.audioEnd == nil })
    }

    @Test("A long sentence with no punctuation is split into word runs")
    func longSentencesAreSplit() {
        let text = (1...100).map { "word\($0)" }.joined(separator: " ")
        let passages = PassageChunker.passages(entry: "e1", transcript: text, timings: [], maxWords: 40)
        #expect(passages.count == 3)
        #expect(passages.map { QuoteLocator.wordCount(QuoteLocator(text).substring($0.range) ?? "") } == [40, 40, 20])
    }

    // MARK: Index lifecycle

    @Test("New entries become searchable; syncing again changes nothing")
    func syncIsIdempotent() throws {
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: WordHashEmbedder())
        let entries = Self.entries
        #expect(try index.sync(entries) == SyncReport(added: 3, embedded: 3))
        #expect(try index.sync(entries) == SyncReport(unchanged: 3))
        #expect(try index.search("beeswax").first?.entry == "e1")
        #expect(try index.search("allotment").first?.entry == "e2")
    }

    @Test("Stemming finds other forms of a word")
    func keywordSearchStems() throws {
        let index = try RetrievalIndex(url: nil, embedder: nil)
        try index.sync(Self.entries)
        #expect(try index.search("started at the allotment").first?.entry == "e2")
    }

    @Test("Re-transcription replaces an entry's passages; old wording stops matching")
    func retranscriptionReindexes() throws {
        let url = try Self.temporaryFile()
        let index = try RetrievalIndex(url: url, maxWords: 40, embedder: WordHashEmbedder())
        var entries = Self.entries
        try index.sync(entries)
        let before = try index.allPassages(of: "e2")

        let corrected = "Started at the community garden plot this morning. Planted broad beans along the fence."
        entries[1] = IndexableEntry(id: "e2", recordedAt: entries[1].recordedAt, transcript: corrected, timings: evenlyTimed(corrected).words)
        #expect(try index.sync(entries) == SyncReport(updated: 1, unchanged: 2, embedded: 1))

        let after = try index.allPassages(of: "e2")
        #expect(Set(after.map(\.id)).isDisjoint(with: before.map(\.id)))
        #expect(after.allSatisfy { QuoteLocator(corrected).substring($0.range) != nil && $0.audioStart != nil })
        #expect(try index.search("allotment", options: SearchOptions()).isEmpty)
        // The replaced wording is gone from the file, not just from results.
        for file in try Self.files(at: url) {
            #expect(file.range(of: Data("allot".utf8)) == nil, "Replaced wording is still in the index file")
        }
        #expect(try index.search("broad beans").first?.entry == "e2")
    }

    @Test("New timings for the same words update the passages' audio times")
    func newTimingsUpdateAudioTimes() throws {
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        let untimed = Self.entries.map { IndexableEntry(id: $0.id, recordedAt: $0.recordedAt, transcript: $0.transcript, timings: []) }
        try index.sync(untimed)
        #expect(try index.allPassages(of: "e1").allSatisfy { $0.audioStart == nil })
        #expect(try index.sync(Self.entries).updated == 3)
        #expect(try index.allPassages(of: "e1").allSatisfy { $0.audioStart != nil })
    }

    @Test("Deleting an entry removes its passages, and its words from the file, with or without FTS5's secure-delete", arguments: [false, true])
    func deletionRemovesText(ftsSecureDelete: Bool) throws {
        let url = try Self.temporaryFile()
        let index = try RetrievalIndex(url: url, maxWords: 40, embedder: WordHashEmbedder(), ftsSecureDelete: ftsSecureDelete)
        #expect(index.ftsSecureDelete == ftsSecureDelete)
        try index.sync(Self.entries)
        let marker = Data("Quillfeather".utf8)
        let stem = Data("quillfeath".utf8)
        #expect(try Self.files(at: url).contains { $0.range(of: marker) != nil }, "The check can't see the text it looks for")
        #expect(try Self.files(at: url).contains { $0.range(of: stem) != nil }, "The check can't see the indexed word it looks for")

        try index.delete(entry: "e3")
        #expect(try index.allPassages(of: "e3").isEmpty)
        #expect(try index.search("Quillfeather", options: SearchOptions()).isEmpty)
        for file in try Self.files(at: url) {
            #expect(file.range(of: marker) == nil, "Deleted text is still in the index file")
            #expect(file.range(of: stem) == nil, "A deleted word is still in the full-text index")
        }
        // Deleting through sync (the entry is gone from the journal) works the same way.
        #expect(try index.sync(Array(Self.entries.prefix(1))).removed == 1)
        #expect(try index.count("passages") == index.allPassages(of: "e1").count)
    }

    @Test("A rebuild from nothing gives the same passages and results")
    func rebuildIsReproducible() throws {
        let url = try Self.temporaryFile()
        var index: RetrievalIndex? = try RetrievalIndex(url: url, maxWords: 40, embedder: WordHashEmbedder())
        try index!.sync(Self.entries)
        let passages = try index!.allPassages(of: "e1")
        let results = try index!.search("drawer beeswax").map(\.entry)
        index = nil

        try RetrievalIndex.removeFiles(at: url)
        let rebuilt = try RetrievalIndex(url: url, maxWords: 40, embedder: WordHashEmbedder())
        #expect(try rebuilt.sync(Self.entries).added == 3)
        #expect(try rebuilt.allPassages(of: "e1") == passages)
        #expect(try rebuilt.search("drawer beeswax").map(\.entry) == results)
    }

    @Test("Changing the chunking or the embedding model rebuilds what depends on it")
    func settingsChangesRebuild() throws {
        let url = try Self.temporaryFile()
        try RetrievalIndex(url: url, maxWords: 40, embedder: WordHashEmbedder()).sync(Self.entries)
        let rechunked = try RetrievalIndex(url: url, maxWords: 5, embedder: WordHashEmbedder())
        #expect(try rechunked.count("entries") == 0)
        #expect(try rechunked.sync(Self.entries).added == 3)
        let newModel = try RetrievalIndex(url: url, maxWords: 5, embedder: WordHashEmbedder(identifier: "other"))
        #expect(try newModel.isEmbedded("e1") == false)
        #expect(try newModel.sync(Self.entries) == SyncReport(unchanged: 3, embedded: 3))
    }

    @Test("When embedding fails, entries stay findable by keyword and are embedded on a later sync")
    func embeddingFailureFallsBackToKeywords() throws {
        let url = try Self.temporaryFile()
        let broken = try RetrievalIndex(url: url, maxWords: 40, embedder: WordHashEmbedder(fails: true))
        #expect(try broken.sync(Self.entries) == SyncReport(added: 3, embeddingFailures: 3))
        #expect(try broken.search("beeswax", options: SearchOptions()).first?.entry == "e1")
        #expect(try broken.isEmbedded("e1") == false)

        let working = try RetrievalIndex(url: url, maxWords: 40, embedder: WordHashEmbedder(fails: false))
        #expect(try working.sync(Self.entries) == SyncReport(unchanged: 3, embedded: 3))
        #expect(try working.isEmbedded("e1"))
    }

    @Test("An unreadable index file is replaced with an empty one and refilled")
    func corruptIndexIsRebuilt() throws {
        let url = try Self.temporaryFile()
        try Data(repeating: 0x2A, count: 4_096).write(to: url)
        #expect(throws: IndexError.self) { try RetrievalIndex(url: url, embedder: nil) }
        let index = try RetrievalIndex.openOrRebuild(url: url, embedder: nil)
        #expect(try index.sync(Self.entries).added == 3)
    }

    @Test("Re-ranking at search time stores nothing, and a question with no matching words finds nothing")
    func rerankingStoresNothing() throws {
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(Self.entries)
        let reranker = WordHashEmbedder()
        #expect(try index.search("waxed drawer fronts", reranker: reranker).first?.entry == "e1")
        #expect(try index.count("passages WHERE vector IS NOT NULL") == 0)
        #expect(try index.search("holiday in Japan", reranker: reranker).isEmpty)
    }

    @Test("A question naming a period ranks entries recorded then first, even ones without matching words")
    func namedPeriodsComeFirst() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let index = try RetrievalIndex(url: nil, embedder: nil)
        try index.sync(Self.entries)
        // All three were recorded in November 2023; only e1 says "beeswax".
        #expect(try index.search("beeswax in November 2023", calendar: utc).map(\.entry) == ["e1", "e2", "e3"])
        #expect(try index.search("beeswax in 2019", calendar: utc).map(\.entry) == ["e1"])
    }

    // MARK: Recording is never at risk

    @Test("A failing index leaves recording, transcription and stored entries untouched")
    func indexFailureNeverTouchesRecording() async throws {
        let transcriber = FakeTranscriber([.success("Sanded the drawer fronts and waxed them."), .success("Planted broad beans at the allotment.")])
        let (journal, _) = try makeJournal(transcriber: transcriber)
        let first = try makeSavedEntry(in: journal)
        await journal.processPending()
        #expect(first.status == .transcribed)
        let stored = (first.transcript, first.wordTimingsData, first.statusRaw, first.summaryStatusRaw)

        // The index can't even be opened (its folder is a file) and the embedder throws.
        let blocker = try Self.temporaryFile()
        try Data("not a folder".utf8).write(to: blocker)
        let unopenable = blocker.appendingPathComponent("Search.sqlite")
        #expect(throws: (any Error).self) { try RetrievalIndex(url: unopenable, embedder: WordHashEmbedder(fails: true)) }
        // Building the index's input reads the journal and changes nothing in it.
        let input = try Self.indexableEntries(in: journal)
        #expect(journal.context.hasChanges == false)
        let inMemory = try RetrievalIndex(url: nil, embedder: WordHashEmbedder(fails: true))
        #expect(try inMemory.sync(input).embeddingFailures == 1)

        // Recording and transcription carry on as before.
        let second = try makeSavedEntry(in: journal)
        await journal.processPending()
        #expect(second.status == .transcribed)
        #expect(journal.audio.fileExists(first.audioFileName) && journal.audio.fileExists(second.audioFileName))
        #expect((first.transcript, first.wordTimingsData, first.statusRaw, first.summaryStatusRaw) == stored)
    }

    // MARK: Fixtures

    static let entries: [IndexableEntry] = {
        let texts = [
            ("e1", "Sanded the drawer fronts today. Then I waxed them with beeswax. The whole flat smells of it."),
            ("e2", "Starting at the allotment this morning. Planted broad beans along the fence."),
            ("e3", "Rafa says Quillfeather is the best bakery on the coast. I'm not convinced yet."),
        ]
        return texts.enumerated().map { offset, pair in
            IndexableEntry(id: pair.0, recordedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(offset) * 86_400), transcript: pair.1, timings: evenlyTimed(pair.1).words)
        }
    }()

    /// How the app would feed the index: transcribed entries, read only.
    static func indexableEntries(in journal: Journal) throws -> [IndexableEntry] {
        let transcribed = EntryStatus.transcribed.rawValue
        let descriptor = FetchDescriptor<Entry>(predicate: #Predicate { $0.statusRaw == transcribed }, sortBy: [SortDescriptor(\.createdAt)])
        return try journal.context.fetch(descriptor).compactMap { entry in
            entry.transcript.map { IndexableEntry(id: entry.id.uuidString, recordedAt: entry.createdAt, transcript: $0, timings: entry.wordTimeline.words) }
        }
    }

    static func temporaryFile() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("UnfoldRetrieval-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("Search.sqlite")
    }

    /// The index file and any companion files SQLite left next to it.
    static func files(at url: URL) throws -> [Data] {
        try FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .map { try Data(contentsOf: $0) }
    }
}

/// A stand-in for the embedding model: each word adds to one of 64
/// dimensions, so texts sharing words point the same way. Deterministic.
nonisolated struct WordHashEmbedder: PassageEmbedder {
    var identifier = "word-hash-64"
    var fails = false

    func vector(for text: String) throws -> [Float] {
        if fails { throw EmbeddingError.unavailable("simulated") }
        var vector = [Float](repeating: 0, count: 64)
        for word in QuoteLocator.words(in: text) where !SearchText.stopWords.contains(word.key) {
            var hash: UInt32 = 2_166_136_261
            for byte in word.key.utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
            vector[Int(hash % 64)] += 1
        }
        return normalized(vector)
    }

    /// One one-hot vector per word, so late interaction counts shared words.
    func tokenVectors(for text: String, contentOnly: Bool) throws -> [[Float]] {
        if fails { throw EmbeddingError.unavailable("simulated") }
        return try QuoteLocator.words(in: text)
            .filter { !contentOnly || !SearchText.stopWords.contains($0.key) }
            .map { try vector(for: $0.key) }
    }
}
