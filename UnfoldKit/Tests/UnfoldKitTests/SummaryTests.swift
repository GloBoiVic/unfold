import Foundation
import SwiftData
import Testing
@testable import UnfoldKit

private let fictionalTranscript = "I repainted the garden gate this morning. Maybe I'll ask Ana about the hedge."

/// A transcribed entry that hasn't been summarized yet.
private func transcribedEntry(in journal: Journal, text: String = fictionalTranscript) throws -> Entry {
    let entry = try makeSavedEntry(in: journal)
    entry.transcript = text
    entry.status = .transcribed
    try journal.context.save()
    return entry
}

@Suite("Summary step")
struct SummaryPipelineTests {
    @Test("A transcribed entry is summarized automatically, and its transcript is untouched")
    func summarizesAfterTranscription() async throws {
        let summarizer = FakeSummarizer()
        summarizer.summaryVersion = 3
        summarizer.onSummarize = { _ in "I repainted the garden gate." }
        let (journal, _) = try makeJournal(transcriber: FakeTranscriber([.success(fictionalTranscript)]), summarizer: summarizer)
        let entry = try makeSavedEntry(in: journal)

        await journal.processPending()

        #expect(entry.summaryStatus == .summarized)
        #expect(entry.summary == "I repainted the garden gate.")
        #expect(entry.summaryVersion == 3)
        #expect(!entry.summaryIsPartial)
        #expect(entry.summaryStats?.kept == 1)
        #expect(journal.recentSummaryStats().map(\.stats) == [entry.summaryStats])
        #expect(entry.transcript == fictionalTranscript)
        #expect(summarizer.requests.map(\.kind) == [.entry])
    }

    @Test("A summary is written even when organizing fails")
    func independentOfOrganizing() async throws {
        let extractor = FakeExtractor { _ in throw TestFailure() }
        let (journal, _) = try makeJournal(extractor: extractor)
        let entry = try transcribedEntry(in: journal)

        await journal.processPending()

        #expect(entry.analysisStatus == .failed)
        #expect(entry.summaryStatus == .summarized)
        #expect(entry.summary != nil)
    }

    @Test("Organizing still runs when summaries can't")
    func organizingIndependentOfSummary() async throws {
        let summarizer = FakeSummarizer()
        summarizer.onSummarize = { _ in throw ExtractionError.busy }
        let (journal, _) = try makeJournal(summarizer: summarizer)
        let entry = try transcribedEntry(in: journal)

        await journal.processPending()

        #expect(entry.summaryStatus == .pending)
        #expect(entry.analysisStatus == .analyzed)
    }

    @Test("When the on-device model is unavailable, summaries wait without using attempts, then resume")
    func waitsForModel() async throws {
        let summarizer = FakeSummarizer()
        summarizer.modelAvailability = .unavailable("Turn on Apple Intelligence.")
        let (journal, _) = try makeJournal(summarizer: summarizer)
        let entry = try transcribedEntry(in: journal)

        await journal.processPending()
        #expect(entry.summaryStatus == .waitingForModel)
        #expect(entry.summaryFailureReason == "Turn on Apple Intelligence.")
        #expect(entry.summaryAttempts == 0)
        #expect(journal.hasEntriesWaitingForModel)
        #expect(summarizer.requests.isEmpty)

        summarizer.modelAvailability = .available
        await journal.processPending()
        #expect(entry.summaryStatus == .summarized)
        #expect(entry.summaryFailureReason == nil)
        #expect(!journal.hasEntriesWaitingForModel)
    }

    @Test("If the model goes away mid-run, the summary waits for it instead of failing")
    func modelGoesAway() async throws {
        let summarizer = FakeSummarizer()
        summarizer.onSummarize = { _ in throw ExtractionError.modelUnavailable("Model removed.") }
        let (journal, _) = try makeJournal(summarizer: summarizer)
        let entry = try transcribedEntry(in: journal)

        await journal.processPending()
        #expect(entry.summaryStatus == .waitingForModel)
        #expect(entry.summaryAttempts == 0)
    }

    @Test("A busy model puts the entry back without using an attempt")
    func busyModel() async throws {
        let summarizer = FakeSummarizer()
        summarizer.onSummarize = { _ in throw ExtractionError.busy }
        let (journal, _) = try makeJournal(summarizer: summarizer)
        let entry = try transcribedEntry(in: journal)

        await journal.processPending()
        #expect(entry.summaryStatus == .pending)
        #expect(entry.summaryAttempts == 0)
    }

    @Test("Summary failures retry automatically, then wait for a manual Retry")
    func retriesThenWaits() async throws {
        let summarizer = FakeSummarizer()
        var failuresLeft = Journal.maxAutomaticAttempts
        summarizer.onSummarize = { request in
            if failuresLeft > 0 {
                failuresLeft -= 1
                throw TestFailure()
            }
            return "I repainted the garden gate."
        }
        let (journal, _) = try makeJournal(summarizer: summarizer)
        let entry = try transcribedEntry(in: journal)

        for _ in 0..<5 { await journal.processPending() }
        #expect(summarizer.requests.count == Journal.maxAutomaticAttempts)
        #expect(entry.summaryStatus == .failed)
        #expect(entry.summaryFailureReason == "Simulated failure")
        #expect(entry.transcript == fictionalTranscript)

        await journal.retrySummary(entry)
        #expect(entry.summaryStatus == .summarized)
        #expect(entry.summary == "I repainted the garden gate.")
    }

    @Test("An entry the model declines fails once, without automatic retries, and Retry tries again")
    func declinedEntry() async throws {
        let summarizer = FakeSummarizer()
        summarizer.onSummarize = { _ in throw ExtractionError.declined }
        let (journal, _) = try makeJournal(summarizer: summarizer)
        let entry = try transcribedEntry(in: journal)

        await journal.processPending()
        await journal.processPending()
        let firstRun = summarizer.requests.count
        #expect(entry.summaryStatus == .failed)
        #expect(entry.summaryFailureReason?.hasPrefix("Apple's on-device model declined to summarize") == true)
        #expect(entry.transcript == fictionalTranscript)

        await journal.retrySummary(entry)
        #expect(summarizer.requests.count > firstRun)
    }

    @Test("Deleting an entry while it is being summarized is safe")
    func deletedMidway() async throws {
        let (journal, _) = try makeJournal()
        let entry = try transcribedEntry(in: journal)
        let summarizer = FakeSummarizer()
        summarizer.onSummarize = { _ in
            try journal.delete(entry)
            return "I repainted the garden gate."
        }
        let other = Journal(container: journal.container, audio: journal.audio, transcriber: FakeTranscriber(), extractor: FakeExtractor(), summarizer: summarizer)

        await other.processPending()
        #expect(try journal.context.fetchCount(FetchDescriptor<Entry>()) == 0)
    }

    @Test("A summary of text that was replaced meanwhile is thrown away")
    func staleSummaryDiscarded() async throws {
        let summarizer = FakeSummarizer()
        let (journal, _) = try makeJournal(summarizer: summarizer)
        let entry = try transcribedEntry(in: journal)
        summarizer.onSummarize = { _ in
            entry.transcript = "A newer fictional transcript about the shed."
            return "I repainted the garden gate."
        }

        await journal.processPending()
        #expect(entry.summary != "I repainted the garden gate.")
    }

    @Test("Summaries survive closing and reopening the journal")
    func persists() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("UnfoldTests-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let summarizer = FakeSummarizer()
            summarizer.onSummarize = { _ in "I repainted the garden gate." }
            let (journal, _) = try makeJournal(summarizer: summarizer, container: try Persistence.makeContainer(url: url))
            _ = try transcribedEntry(in: journal)
            await journal.processPending()
        }

        let reopened = try Persistence.makeContainer(url: url)
        let entry = try #require(try reopened.mainContext.fetch(FetchDescriptor<Entry>()).first)
        #expect(entry.summary == "I repainted the garden gate.")
        #expect(entry.summaryStatus == .summarized)
    }
}

@Suite("Summary recovery")
struct SummaryRecoveryTests {
    @Test("Summarizing cut off by a crash resumes on next launch")
    func resumesAfterCrash() async throws {
        let (journal, _) = try makeJournal()
        let entry = try transcribedEntry(in: journal)
        entry.summaryStatus = .summarizing  // the app died here
        try journal.context.save()

        try journal.recoverInterruptedWork()
        #expect(entry.summaryStatus == .pending)
        #expect(entry.summaryAttempts == 1)

        await journal.processPending()
        #expect(entry.summaryStatus == .summarized)
    }

    @Test("An entry that keeps crashing summaries stops retrying by itself")
    func crashLoopGuard() throws {
        let (journal, _) = try makeJournal()
        let entry = try transcribedEntry(in: journal)

        for _ in 0..<Journal.maxAutomaticAttempts {
            entry.summaryStatus = .summarizing
            try journal.recoverInterruptedWork()
        }
        #expect(entry.summaryStatus == .failed)
        #expect(entry.summaryFailureReason != nil)
        #expect(entry.transcript == fictionalTranscript)
    }

    @Test("Summaries written by an older version are written again, keeping the old one until replaced")
    func outdatedVersion() async throws {
        let summarizer = FakeSummarizer()
        summarizer.summaryVersion = 2
        let (journal, _) = try makeJournal(summarizer: summarizer)
        let entry = try transcribedEntry(in: journal)
        entry.summary = "An older summary."
        entry.summaryStatus = .summarized
        entry.summaryVersion = 1
        try journal.context.save()

        try journal.recoverInterruptedWork()
        #expect(entry.summaryStatus == .pending)
        #expect(entry.summary == "An older summary.")

        summarizer.onSummarize = { _ in "I repainted the garden gate." }
        await journal.processPending()
        #expect(entry.summary == "I repainted the garden gate.")
        #expect(entry.summaryVersion == 2)
    }

    @Test("Re-transcribing clears the old summary and writes one from the new text")
    func resetOnRetranscribe() async throws {
        let newText = "New fictional transcript about the yard and the shed."
        let summarizer = FakeSummarizer()
        let (journal, _) = try makeJournal(transcriber: FakeTranscriber([.success(newText)]), summarizer: summarizer)
        let entry = try transcribedEntry(in: journal)
        await journal.processPending()
        #expect(entry.summary == "I repainted the garden gate this morning.")

        // Re-transcribing pauses before summarizing, so the reset is visible.
        summarizer.modelAvailability = .unavailable("Not ready.")
        await journal.retranscribe(entry)
        #expect(entry.transcript == newText)
        #expect(entry.summary == nil)
        #expect(entry.summaryStats == nil)
        #expect(entry.summaryStatus == .waitingForModel)
        #expect(entry.summaryAttempts == 0)

        summarizer.modelAvailability = .available
        await journal.processPending()
        #expect(entry.summary == newText)
        #expect(summarizer.requests.last?.text == newText)
    }
}

/// The entry model as it shipped before summaries, to prove old journals open.
enum PreSummarySchema {
    @Model
    final class Entry {
        @Attribute(.unique) var id: UUID
        var createdAt: Date
        var audioFileName: String
        var duration: TimeInterval
        var transcript: String?
        var statusRaw: String
        var failureReason: String?
        var transcriptionAttempts: Int
        var analysisStatusRaw: String = AnalysisStatus.pending.rawValue
        var analysisAttempts: Int = 0
        var analysisFailureReason: String?
        var analysisVersion: Int = 0
        var analyzedAt: Date?
        var passages: [Passage] = []
        var themes: [EntryTheme] = []
        var declinedSectionCount: Int = 0
        @Attribute(.externalStorage) var wordTimingsData: Data?
        var retranscriptionRaw: String?
        var retranscriptionAttempts: Int = 0
        var retranscriptionFailureReason: String?

        init(id: UUID, transcript: String) {
            self.id = id
            createdAt = Date(timeIntervalSince1970: 1_760_000_000)
            audioFileName = "old.m4a"
            duration = 12
            self.transcript = transcript
            statusRaw = EntryStatus.transcribed.rawValue
            transcriptionAttempts = 0
        }
    }
}

/// The entry model from the first build with summaries, before their counts.
enum PreSummaryStatsSchema {
    @Model
    final class Entry {
        @Attribute(.unique) var id: UUID
        var createdAt: Date
        var audioFileName: String
        var duration: TimeInterval
        var transcript: String?
        var statusRaw: String
        var failureReason: String?
        var transcriptionAttempts: Int
        var analysisStatusRaw: String = AnalysisStatus.pending.rawValue
        var analysisAttempts: Int = 0
        var analysisFailureReason: String?
        var analysisVersion: Int = 0
        var analyzedAt: Date?
        var passages: [Passage] = []
        var themes: [EntryTheme] = []
        var declinedSectionCount: Int = 0
        @Attribute(.externalStorage) var wordTimingsData: Data?
        var retranscriptionRaw: String?
        var retranscriptionAttempts: Int = 0
        var retranscriptionFailureReason: String?
        var summary: String?
        var summaryStatusRaw: String = SummaryStatus.pending.rawValue
        var summaryAttempts: Int = 0
        var summaryFailureReason: String?
        var summaryVersion: Int = 0
        var summaryIsPartial: Bool = false

        init(id: UUID, transcript: String) {
            self.id = id
            createdAt = Date(timeIntervalSince1970: 1_760_000_000)
            audioFileName = "old.m4a"
            duration = 12
            self.transcript = transcript
            statusRaw = EntryStatus.transcribed.rawValue
            transcriptionAttempts = 0
        }
    }
}

@Suite("Migrating journals from before summaries")
struct SummaryMigrationTests {
    @Test("A journal saved before summaries opens intact, and its entries are summarized on first launch")
    func oldStoreOpensAndSummarizes() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("UnfoldTests-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        let id = UUID()
        let transcript = "Hal says boats like Wren just want attention. I sanded the hull on Saturday."
        let quote = try #require(QuoteLocator(transcript).locate("I sanded the hull on Saturday"))
        let timings = try JSONEncoder().encode(evenlyTimed(transcript).words)
        do {
            let old = try ModelContainer(
                for: PreSummarySchema.Entry.self,
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
            )
            let entry = PreSummarySchema.Entry(id: id, transcript: transcript)
            entry.analysisStatusRaw = AnalysisStatus.analyzed.rawValue
            entry.analysisVersion = 1
            entry.passages = [Passage(kind: .reportedAction, quote: "I sanded the hull on Saturday", range: quote)]
            entry.wordTimingsData = timings
            old.mainContext.insert(entry)
            try old.mainContext.save()
        }

        let container = try Persistence.makeContainer(url: url)
        let entry = try #require(try container.mainContext.fetch(FetchDescriptor<Entry>()).first)
        #expect(entry.id == id)
        #expect(entry.transcript == transcript)
        #expect(entry.analysisStatus == .analyzed)
        #expect(entry.passages.first?.range == quote)
        #expect(entry.wordTimingsData == timings)
        #expect(entry.summary == nil)
        #expect(entry.summaryStatus == .pending)

        let extractor = FakeExtractor()
        let (journal, _) = try makeJournal(extractor: extractor, container: container)
        try journal.recoverInterruptedWork()
        await journal.processPending()
        #expect(entry.summaryStatus == .summarized)
        #expect(entry.summary == "Hal says boats like Wren just want attention.")
        // Organizing isn't redone just because summaries arrived.
        #expect(extractor.requests.isEmpty)
        #expect(entry.passages.first?.range == quote)
    }
}

@Suite("Writing summaries")
struct EntrySummarizerTests {
    /// Fictional sentences of ten words each, numbered so parts can be told apart.
    func longTranscript(sentences: Int) -> String {
        (1...sentences).map { "Sentence \($0) is about the boat and the yard today." }.joined(separator: " ")
    }

    @Test("Summaries grow about a sentence per minute and a half of talking, up to ten")
    func lengthGrows() {
        #expect(EntrySummarizer.sentenceTarget(forWords: 90) == 2...3)
        #expect(EntrySummarizer.sentenceTarget(forWords: 400) == 2...3)
        #expect(EntrySummarizer.sentenceTarget(forWords: 600) == 3...4)
        #expect(EntrySummarizer.sentenceTarget(forWords: 750) == 4...5)
        #expect(EntrySummarizer.sentenceTarget(forWords: 1_800) == 8...9)
        #expect(EntrySummarizer.sentenceTarget(forWords: 2_250) == 9...10)
        #expect(EntrySummarizer.sentenceTarget(forWords: 9_000) == 9...10)
    }

    @Test("A normal entry takes one request for the whole transcript")
    func oneRequest() async throws {
        let fake = FakeSummarizer()
        fake.onSummarize = { _ in "I repainted the garden gate. I might ask Ana about the hedge." }
        let result = try await EntrySummarizer(summarizer: fake).summarize(fictionalTranscript)

        #expect(fake.requests == [SummaryRequest(kind: .entry, text: fictionalTranscript, sentences: 2...3)])
        #expect(result.text == "I repainted the garden gate. I might ask Ana about the hedge.")
        #expect(!result.isPartial)
    }

    @Test("A long entry is summarized in equal parts, one short paragraph each, in order")
    func longEntryInParts() async throws {
        let fake = FakeSummarizer()
        let transcript = longTranscript(sentences: 90)
        let result = try await EntrySummarizer(summarizer: fake).summarize(transcript)

        let parts = fake.requests.filter { $0.kind == .part }
        #expect(parts.count == 3)
        #expect(!fake.requests.contains { $0.kind == .entry || $0.kind == .combine })
        #expect(parts.map(\.text).joined(separator: " ") == transcript)
        // Five sentences shared out, earlier parts first.
        #expect(parts.map(\.sentences) == [2...2, 2...2, 1...1])
        // The fake notes each part with its first sentence.
        let firsts = parts.map { String($0.text.prefix { $0 != "." }) + "." }
        #expect(result.text == firsts.joined(separator: "\n\n"))
        #expect(firsts == ["Sentence 1 is about the boat and the yard today.", "Sentence 31 is about the boat and the yard today.", "Sentence 61 is about the boat and the yard today."])
        #expect(result.stats.parts == 3)
        #expect(result.stats.target == 5)
    }

    @Test("A run-on transcript with no full stops is still split into equal parts")
    func runOnSplitsEvenly() async throws {
        let fake = FakeSummarizer()
        fake.onSummarize = { _ in "I talked about the boat." }
        let transcript = (1...900).map { "word\($0)" }.joined(separator: " ")
        let result = try await EntrySummarizer(summarizer: fake).summarize(transcript)

        let sizes = fake.requests.map { QuoteLocator.wordCount($0.text) }
        #expect(sizes.count == 3)
        #expect(sizes.reduce(0, +) == 900)
        #expect(sizes.allSatisfy { abs($0 - 300) <= 30 })
        #expect(result.text.components(separatedBy: "\n\n").count == 3)
    }

    @Test("Counts say how many sentences were written, kept, dropped and cut, without any text")
    func statsCounted() async throws {
        let fake = FakeSummarizer()
        fake.onSummarize = { _ in "I repainted the garden gate. It seems the hedge bothers me. I talked to Marcus. I'll ask Ana. Ana has a hedge." }
        let result = try await EntrySummarizer(summarizer: fake).summarize(fictionalTranscript)

        #expect(result.text == "I repainted the garden gate. I'll ask Ana. Ana has a hedge.")
        #expect(result.stats.parts == 1)
        #expect(result.stats.written == 5)
        #expect(result.stats.kept == 3)
        #expect(result.stats.droppedForWording == 1)
        #expect(result.stats.droppedForNames == 1)
        #expect(result.stats.cutForLength == 0)
        #expect(result.stats.words == QuoteLocator.wordCount(fictionalTranscript))
    }

    @Test("A transcript longer than the model's room is split even when it is short in words")
    func overBudget() async throws {
        let fake = FakeSummarizer()
        fake.sectionTokenBudget = 50
        let result = try await EntrySummarizer(summarizer: fake).summarize(longTranscript(sentences: 12))
        #expect(fake.requests.allSatisfy { $0.kind == .part })
        #expect(fake.requests.count == 3)
        #expect(result.stats.parts == 3)
    }

    @Test("Notes are combined only when they won't fit the summary's length")
    func combinesWhenTooMany() async throws {
        let fake = FakeSummarizer()
        fake.sectionTokenBudget = 50
        fake.onSummarize = { request in
            request.kind == .combine ? "I worked on the boat and the yard." : "I talked about the boat. I talked about the yard."
        }
        let result = try await EntrySummarizer(summarizer: fake).summarize(longTranscript(sentences: 60))

        #expect(fake.requests.filter { $0.kind == .part }.count > 6)
        #expect(fake.requests.last?.kind == .combine)
        #expect(fake.requests.last?.sentences == 3...4)
        #expect(result.text == "I worked on the boat and the yard.")
        #expect(result.stats.combined)
    }

    @Test("A part the model declines is left out, the rest is kept, and the summary says it is partial")
    func declinedPart() async throws {
        let fake = FakeSummarizer()
        fake.onSummarize = { request in
            if request.text.contains("Sentence 25 ") { throw ExtractionError.declined }
            return String(request.text.prefix { $0 != "." }) + "."
        }
        let result = try await EntrySummarizer(summarizer: fake).summarize(longTranscript(sentences: 60))

        #expect(result.isPartial)
        #expect(!result.text.contains("Sentence 25 "))
        #expect(result.text.hasPrefix("Sentence 1 is"))
        #expect(result.text.hasSuffix("Sentence 31 is about the boat and the yard today."))
        #expect(result.stats.declinedParts == 1)
    }

    @Test("A whole entry the model declines is retried in halves before giving up")
    func declinedWhole() async throws {
        let fake = FakeSummarizer()
        fake.onSummarize = { _ in throw ExtractionError.declined }
        await #expect(throws: ExtractionError.declined) {
            try await EntrySummarizer(summarizer: fake).summarize(fictionalTranscript)
        }
        #expect(fake.requests.first?.kind == .entry)
        #expect(fake.requests.dropFirst().allSatisfy { $0.kind == .part })
        #expect(fake.requests.count > 1)
    }

    @Test("A sentence naming someone the speaker never mentioned is dropped")
    func ungroundedNameDropped() async throws {
        let fake = FakeSummarizer()
        fake.onSummarize = { _ in "I repainted the garden gate. I'll ask Marcus about the hedge." }
        let result = try await EntrySummarizer(summarizer: fake).summarize(fictionalTranscript)
        #expect(result.text == "I repainted the garden gate.")
    }

    @Test("A name spelled a little differently from the speech transcript is kept")
    func nameSpellingTolerance() {
        let said = "pria came by with the plan and Tom liked it"
        #expect(EntrySummarizer.faithful("Priya came by with the plan.", to: said, maxSentences: 2) == "Priya came by with the plan.")
        #expect(EntrySummarizer.faithful("Then Marcus came by.", to: said, maxSentences: 2) == nil)
        #expect(EntrySummarizer.isOneEditAway("priya", "pria"))
        #expect(!EntrySummarizer.isOneEditAway("marcus", "maria"))
    }

    @Test("Plain report words are kept; only interpretation, judgment and advice are checked")
    func plainWordsKept() {
        let said = "I told Jo about the flat and we picked a date."
        let kept = EntrySummarizer.faithful(
            "Jo suggested a date. It's likely the flat is ready. It's important to Jo. I need to pack.",
            to: said, maxSentences: 6
        )
        #expect(kept == "Jo suggested a date. It's likely the flat is ready. It's important to Jo. I need to pack.")
    }

    @Test("Interpretive or psychological words are dropped unless the speaker used them")
    func interpretationDropped() {
        let said = "I repainted the garden gate. Work has been stressful and I should call Jo."
        let kept = EntrySummarizer.faithful(
            "I repainted the gate. It seems I'm coping with anxiety. Work has been stressful. I should call Jo.",
            to: said, maxSentences: 6
        )
        #expect(kept == "I repainted the gate. Work has been stressful. I should call Jo.")
    }

    @Test("Names said by the speaker are kept, possessives included, and the summary is capped")
    func namesAndCap() {
        let said = "Jo rang about Wren. Ines left lemon curd. Tom moved the date."
        let kept = EntrySummarizer.faithful(
            "Summary: Jo's call was about Wren. Ines left lemon curd. Tom moved the date.",
            to: said, maxSentences: 2
        )
        #expect(kept == "Jo's call was about Wren. Ines left lemon curd.")
        #expect(EntrySummarizer.faithful("Ines was singing.", to: "I could hear Ines's singing.", maxSentences: 2) == "Ines was singing.")
    }

    @Test("When nothing the model wrote holds up, no summary is kept")
    func nothingFaithful() async throws {
        let fake = FakeSummarizer()
        fake.onSummarize = { _ in "Marcus seems anxious." }
        await #expect(throws: SummaryError.nothingFaithful) {
            try await EntrySummarizer(summarizer: fake).summarize(fictionalTranscript)
        }
    }
}

@Suite("Migrating journals from the first summaries build")
struct SummaryStatsMigrationTests {
    @Test("A journal with first-version summaries opens, keeps them, and rewrites them after an update")
    func firstVersionStoreOpens() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("UnfoldTests-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let old = try ModelContainer(
                for: PreSummaryStatsSchema.Entry.self,
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
            )
            let entry = PreSummaryStatsSchema.Entry(id: UUID(), transcript: fictionalTranscript)
            entry.summary = "A first-version summary."
            entry.summaryStatusRaw = SummaryStatus.summarized.rawValue
            entry.summaryVersion = 1
            old.mainContext.insert(entry)
            try old.mainContext.save()
        }

        let container = try Persistence.makeContainer(url: url)
        let entry = try #require(try container.mainContext.fetch(FetchDescriptor<Entry>()).first)
        #expect(entry.summary == "A first-version summary.")
        #expect(entry.summaryStats == nil)

        let summarizer = FakeSummarizer()
        summarizer.summaryVersion = 2
        let (journal, _) = try makeJournal(summarizer: summarizer, container: container)
        try journal.recoverInterruptedWork()
        #expect(entry.summary == "A first-version summary.")
        await journal.processPending()
        #expect(entry.summary == "I repainted the garden gate this morning.")
        #expect(entry.summaryStats != nil)
    }
}
