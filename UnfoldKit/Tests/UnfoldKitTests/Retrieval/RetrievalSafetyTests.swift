import Foundation
import Testing
@testable import UnfoldKit

/// What the search index promises when things go wrong (issue #50, #66):
/// an interrupted deletion or re-transcription never leaves recoverable old
/// text after the next sync, a deleted entry never comes back, and nothing
/// built on a passage can show words that are no longer in the transcript.
@Suite("Retrieval safety", .serialized)
struct RetrievalSafetyTests {
    struct Killed: Error {}

    enum Operation: String, CaseIterable {
        /// The person deletes e3, which says "Quillfeather".
        case delete
        /// e2 is re-transcribed; its old wording said "allotment".
        case retranscribe
    }

    static let corrected = "Started at the community garden plot this morning. Planted broad beans along the fence."

    /// The journal after the operation, as the next sync would read it.
    static func journal(after operation: Operation) -> [IndexableEntry] {
        var entries = RetrievalIndexTests.entries
        switch operation {
        case .delete:
            entries.removeLast()
        case .retranscribe:
            entries[1] = IndexableEntry(id: "e2", recordedAt: entries[1].recordedAt, transcript: corrected, timings: evenlyTimed(corrected).words)
        }
        return entries
    }

    /// Words of the old text, as stored (content) and as indexed (stem).
    static func oldWords(_ operation: Operation) -> [String] {
        operation == .delete ? ["Quillfeather", "quillfeath"] : ["allotment", "allot"]
    }

    static func contains(_ folder: URL, _ word: String) throws -> Bool {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .contains { try Data(contentsOf: $0).range(of: Data(word.utf8)) != nil }
    }

    static func run(_ operation: Operation, on index: RetrievalIndex) throws {
        switch operation {
        case .delete: try index.delete(entry: "e3")
        case .retranscribe: try index.sync(journal(after: .retranscribe))
        }
    }

    // MARK: Interrupted deletion and re-transcription

    @Test(
        "Killed at any point of a deletion or re-transcription, the next open and sync leave no old text",
        arguments: [Operation.delete, .retranscribe].flatMap { op in [false, true].map { (op, $0) } }, [RetrievalIndex.Checkpoint.beforeCommit, .beforeScrub]
    )
    func interruptionLeavesNoOldText(_ setup: (Operation, Bool), stop: RetrievalIndex.Checkpoint) throws {
        let (operation, ftsSecureDelete) = setup
        let url = try RetrievalIndexTests.temporaryFile()
        let crash = try RetrievalIndexTests.temporaryFile()
        try FileManager.default.removeItem(at: crash.deletingLastPathComponent())
        var index: RetrievalIndex? = try RetrievalIndex(url: url, embedder: WordHashEmbedder(), ftsSecureDelete: ftsSecureDelete)
        try index!.sync(RetrievalIndexTests.entries)

        // At the checkpoint, copy every file as it is on disk (what a crash
        // would leave, rollback journal included), then stop.
        index!.interruption = { checkpoint in
            guard checkpoint == stop else { return }
            try FileManager.default.copyItem(at: url.deletingLastPathComponent(), to: crash.deletingLastPathComponent())
            throw Killed()
        }
        #expect(throws: Killed.self) { try Self.run(operation, on: index!) }
        index = nil
        // What the crash left still holds old words, so the check below can see them.
        let (stored, indexed) = (Self.oldWords(operation)[0], Self.oldWords(operation)[1])
        if stop == .beforeCommit {
            #expect(try Self.contains(crash.deletingLastPathComponent(), stored), "The check can't see \(stored)")
            // Mid-transaction, SQLite's rollback journal holds the original pages; the next open must roll it back.
            #expect(FileManager.default.fileExists(atPath: crash.path + "-journal"))
        } else {
            // Committed: secure_delete already zeroed the stored text.
            #expect(try !Self.contains(crash.deletingLastPathComponent(), stored))
            // With FTS5's secure-delete it's gone already; without, it waits for the scrub.
            #expect(try Self.contains(crash.deletingLastPathComponent(), indexed) == !ftsSecureDelete)
        }

        // Next launch: open what the crash left and sync with the journal as it now is.
        let relaunched = try RetrievalIndex.openOrRebuild(url: crash, embedder: WordHashEmbedder(), ftsSecureDelete: ftsSecureDelete)
        try relaunched.sync(Self.journal(after: operation))
        #expect(!FileManager.default.fileExists(atPath: crash.path + "-journal"))
        for word in Self.oldWords(operation) {
            #expect(try !Self.contains(crash.deletingLastPathComponent(), word), "\(word) survived \(operation) stopped \(stop)")
        }
        #expect(try relaunched.search(Self.oldWords(operation)[0]).isEmpty)
        if operation == .delete {
            #expect(try relaunched.allPassages(of: "e3").isEmpty)
            if stop == .beforeScrub {
                // The delete committed, so a stale copy of the journal that still has e3 doesn't bring it back.
                #expect(try relaunched.sync(RetrievalIndexTests.entries).skippedDeleted == 1)
                #expect(try relaunched.allPassages(of: "e3").isEmpty)
                #expect(try !Self.contains(crash.deletingLastPathComponent(), "Quillfeather"))
            } else {
                // Rolled back, the delete left no record; the journal, which no longer has e3, decides.
                #expect(try !relaunched.isDeleted("e3"))
            }
        } else {
            #expect(try relaunched.search("broad beans").first?.entry == "e2")
        }
    }

    // MARK: Which files hold the words

    @Test(
        "After a deletion or re-transcription, the index is one file with no companion files, and none of its files holds the old words",
        arguments: [Operation.delete, .retranscribe], [false, true]
    )
    func noCompanionFileKeepsOldWords(_ operation: Operation, ftsSecureDelete: Bool) throws {
        let url = try RetrievalIndexTests.temporaryFile()
        let folder = url.deletingLastPathComponent()
        let index = try RetrievalIndex(url: url, embedder: nil, ftsSecureDelete: ftsSecureDelete)
        #expect(index.journalMode == "delete")
        try index.sync(RetrievalIndexTests.entries)
        for word in Self.oldWords(operation) { #expect(try Self.contains(folder, word), "The check can't see \(word)") }

        try Self.run(operation, on: index)
        // Committed: SQLite deleted its rollback journal; there is no WAL or shared-memory file.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [url.lastPathComponent])
        for word in Self.oldWords(operation) {
            #expect(try !Self.contains(folder, word), "\(word) is still in a file after \(operation)")
        }
    }

    @Test("A rollback journal left by a crash is rolled back and deleted as soon as the index is opened")
    func leftoverJournalIsRemovedOnOpen() throws {
        let url = try RetrievalIndexTests.temporaryFile()
        let crash = try RetrievalIndexTests.temporaryFile()
        try FileManager.default.removeItem(at: crash.deletingLastPathComponent())
        var index: RetrievalIndex? = try RetrievalIndex(url: url, embedder: nil)
        try index!.sync(RetrievalIndexTests.entries)
        index!.interruption = { checkpoint in
            guard checkpoint == .beforeCommit else { return }
            try FileManager.default.copyItem(at: url.deletingLastPathComponent(), to: crash.deletingLastPathComponent())
            throw Killed()
        }
        #expect(throws: Killed.self) { try index!.delete(entry: "e3") }
        index = nil
        #expect(FileManager.default.fileExists(atPath: crash.path + "-journal"))
        #expect(try Self.contains(crash.deletingLastPathComponent(), "Quillfeather"))

        // Opening alone, with no sync: the journal is played back and deleted.
        let reopened = try RetrievalIndex(url: crash, embedder: nil)
        #expect(!FileManager.default.fileExists(atPath: crash.path + "-journal"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: crash.deletingLastPathComponent().path) == [crash.lastPathComponent])
        // The delete was rolled back with it, so the next sync, from a journal without e3, removes it again.
        #expect(try reopened.sync(Self.journal(after: .delete)).removed == 1)
        #expect(try !Self.contains(crash.deletingLastPathComponent(), "Quillfeather"))
        #expect(try !Self.contains(crash.deletingLastPathComponent(), "quillfeath"))
    }

    @Test("Opening an index whose deletion wasn't scrubbed scrubs it before anything else")
    func pendingScrubRunsOnOpen() throws {
        let url = try RetrievalIndexTests.temporaryFile()
        var index: RetrievalIndex? = try RetrievalIndex(url: url, embedder: nil, ftsSecureDelete: false)
        try index!.sync(RetrievalIndexTests.entries)
        index!.interruption = { if $0 == .beforeScrub { throw Killed() } }
        #expect(throws: Killed.self) { try index!.delete(entry: "e3") }
        index = nil
        #expect(try Self.contains(url.deletingLastPathComponent(), "quillfeath"))

        // Opening alone, with no sync, removes it.
        _ = try RetrievalIndex(url: url, embedder: nil, ftsSecureDelete: false)
        #expect(try !Self.contains(url.deletingLastPathComponent(), "quillfeath"))
    }

    @Test("An entry deleted from the journal while no sync ran can't be shown, and goes at the next sync")
    func deletedWhileNoSyncRan() throws {
        let url = try RetrievalIndexTests.temporaryFile()
        let index = try RetrievalIndex(url: url, embedder: nil)
        try index.sync(RetrievalIndexTests.entries)

        // The journal deletes e3; the index hasn't heard yet and still finds it.
        let journal = Self.journal(after: .delete)
        let hit = try #require(index.search("Quillfeather").first)
        #expect(hit.entry == "e3")
        let current = journal.first { $0.id == hit.entry }
        #expect(PassageResolver.resolve(try #require(hit.passages.first), in: current) == .missing)

        #expect(try index.sync(journal).removed == 1)
        #expect(try index.search("Quillfeather").isEmpty)
        #expect(try !Self.contains(url.deletingLastPathComponent(), "Quillfeather"))
        #expect(try !Self.contains(url.deletingLastPathComponent(), "quillfeath"))
    }

    @Test("Only the person's delete is permanent: an entry missing from one sync comes back when the journal has it again")
    func missingFromOneSyncIsNotDeleted() throws {
        let index = try RetrievalIndex(url: nil, embedder: nil)
        try index.sync(RetrievalIndexTests.entries)
        // A fetch that briefly came back short drops e3 from the index...
        #expect(try index.sync(Self.journal(after: .delete)).removed == 1)
        #expect(try !index.isDeleted("e3"))
        // ...and the next full sync restores it, because the journal still has it.
        #expect(try index.sync(RetrievalIndexTests.entries).added == 1)
        #expect(try index.search("Quillfeather").first?.entry == "e3")

        // After the person deletes it, a stale copy can't bring it back.
        try index.delete(entry: "e3")
        #expect(try index.sync(RetrievalIndexTests.entries).skippedDeleted == 1)
        #expect(try index.search("Quillfeather").isEmpty)
    }

    @Test("Adding entries doesn't mark the file as needing a scrub")
    func addingDoesNotScheduleScrub() throws {
        let index = try RetrievalIndex(url: nil, embedder: nil)
        var scrubs = 0
        index.interruption = { if $0 == .beforeScrub { scrubs += 1 } }
        try index.sync(RetrievalIndexTests.entries)
        try index.sync(RetrievalIndexTests.entries)
        #expect(scrubs == 0)
        #expect(try !index.scrubPending)
    }

    // MARK: Stale passage references

    static let original = RetrievalIndexTests.entries[0]

    static func passage() throws -> IndexedPassage {
        try #require(PassageChunker.passages(entry: original.id, transcript: original.transcript, timings: original.timings, maxWords: 8).last)
    }

    @Test("A passage from the current transcript resolves to its words and audio times")
    func currentPassageResolves() throws {
        let passage = try Self.passage()
        guard case .current(let text, let context, let range, let start, let end) = PassageResolver.resolve(passage, in: Self.original) else {
            Issue.record("Not current")
            return
        }
        #expect(text == QuoteLocator(Self.original.transcript).substring(passage.range))
        #expect(context == QuoteLocator(Self.original.transcript).substring(passage.context))
        #expect(context.contains(text))
        #expect(range == passage.range)
        #expect(start == passage.audioStart && end == passage.audioEnd)
        // Known only by its ID, the context comes from the sentences around it.
        guard case .current(let byID, let idContext, _, _, _) = PassageResolver.resolve(passageID: passage.id, textFingerprint: passage.textFingerprint, timingFingerprint: passage.timingFingerprint, in: Self.original) else {
            Issue.record("Not current by ID")
            return
        }
        #expect(byID == text && idContext.contains(text))
    }

    @Test("A citation keeps a fingerprint of its quote, never the words")
    func citationHoldsNoWords() throws {
        let passage = try Self.passage()
        let citation = try #require(Citation(passage: passage, in: Self.original))
        let quote = try #require(QuoteLocator(Self.original.transcript).substring(passage.range))
        let stored = Mirror(reflecting: citation).children.map { String(describing: $0.value) }.joined(separator: " ")
        #expect(!stored.contains(quote))
        for word in QuoteLocator.words(in: quote).map(\.key) where word.count > 3 {
            #expect(!stored.lowercased().contains(word.lowercased()), "\(word) is stored in the citation")
        }
        guard case .current(let text, _, _, _, _) = PassageResolver.resolve(citation, in: Self.original) else {
            Issue.record("Not current")
            return
        }
        #expect(text == quote)
    }

    @Test("After re-transcription, a passage and any quote built on it are stale, even where the words line up")
    func retranscribedIsStale() throws {
        let passage = try Self.passage()
        let citation = try #require(Citation(passage: passage, in: Self.original))
        // Same length and the same words at the passage's range, one word changed elsewhere.
        let edited = Self.original.transcript.replacingOccurrences(of: "Sanded", with: "Buffed")
        let retranscribed = IndexableEntry(id: Self.original.id, recordedAt: Self.original.recordedAt, transcript: edited, timings: evenlyTimed(edited).words)
        #expect(QuoteLocator(edited).substring(passage.range).map(Fingerprint.quote) == citation.quoteFingerprint)
        #expect(PassageResolver.resolve(passage, in: retranscribed) == .stale(.retranscribed))
        #expect(PassageResolver.resolve(citation, in: retranscribed) == .stale(.retranscribed))
    }

    @Test("Same words with new timings: stale, because the audio times would be wrong")
    func retimedIsStale() throws {
        let passage = try Self.passage()
        let slower = Self.original.timings.map { WordTiming(range: $0.range, start: $0.start * 2, end: $0.end * 2) }
        let retimed = IndexableEntry(id: Self.original.id, recordedAt: Self.original.recordedAt, transcript: Self.original.transcript, timings: slower)
        #expect(PassageResolver.resolve(passage, in: retimed) == .stale(.retimed))
        #expect(PassageResolver.resolve(try #require(Citation(passage: passage, in: Self.original)), in: retimed) == .stale(.retimed))
    }

    @Test("A deleted entry, a forged ID or a quote that isn't at its range shows nothing")
    func missingAndMismatched() throws {
        let passage = try Self.passage()
        #expect(PassageResolver.resolve(passage, in: nil) == .missing)
        #expect(PassageResolver.resolve(passage, in: RetrievalIndexTests.entries[1]) == .missing)
        let fp = (passage.textFingerprint, passage.timingFingerprint)
        #expect(PassageResolver.resolve(passageID: "e1@5000+20", textFingerprint: fp.0, timingFingerprint: fp.1, in: Self.original) == .missing)
        #expect(PassageResolver.resolve(passageID: "e1-nonsense", textFingerprint: fp.0, timingFingerprint: fp.1, in: Self.original) == .missing)
        let wrongQuote = Citation(entry: "e1", range: passage.range, quoteFingerprint: Fingerprint.quote("words the person never said"), textFingerprint: fp.0, timingFingerprint: fp.1)
        #expect(PassageResolver.resolve(wrongQuote, in: Self.original) == .stale(.quoteMismatch))
        // A shorter quote inside the passage is fine while it matches.
        let partial = try #require(Citation(range: QuoteRange(location: passage.range.location, length: 5), in: Self.original))
        guard case .current = PassageResolver.resolve(partial, in: Self.original) else {
            Issue.record("A matching partial quote didn't resolve")
            return
        }
    }

    @Test("Search results found before a re-transcription was indexed resolve as stale, and as current after the sync")
    func searchResultsAreCheckedAgainstTheJournal() throws {
        let index = try RetrievalIndex(url: nil, embedder: nil)
        try index.sync(RetrievalIndexTests.entries)
        let journal = Self.journal(after: .retranscribe)
        let e2 = journal[1]
        let before = try #require(index.search("allotment").first?.passages.first)
        #expect(PassageResolver.resolve(before, in: e2) == .stale(.retranscribed))

        try index.sync(journal)
        let after = try #require(index.search("broad beans").first?.passages.first)
        guard case .current(let text, _, _, _, _) = PassageResolver.resolve(after, in: e2) else {
            Issue.record("Not current after sync")
            return
        }
        #expect(Self.corrected.contains(text))
    }
}
