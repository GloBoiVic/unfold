import CoreMedia
import Foundation
import Speech
import SwiftData
import Testing
@testable import UnfoldKit

/// Builds speech-model style output: each piece is a run, optionally timed.
private func spoken(_ pieces: [(String, ClosedRange<Double>?)]) -> AttributedString {
    var text = AttributedString()
    for (piece, time) in pieces {
        var run = AttributedString(piece)
        if let time {
            run.audioTimeRange = CMTimeRange(
                start: CMTime(seconds: time.lowerBound, preferredTimescale: 1000),
                end: CMTime(seconds: time.upperBound, preferredTimescale: 1000)
            )
        }
        text.append(run)
    }
    return text
}

private func words(_ result: TranscriptionResult) -> [String] {
    result.words.compactMap { $0.range.range(in: result.text).map { String(result.text[$0]) } }
}

@Suite("Word timings")
struct WordTimingTests {
    @Test("Each word gets the time the speech model gave it, without spaces or punctuation")
    func alignsWords() {
        let result = TranscriptionResult(transcribed: spoken([
            (" I", 0.2...0.4), (" walked", 0.4...0.9), (" to", 0.9...1.0), (" the", 1.0...1.1), (" harbor.", 1.1...1.8),
        ]))
        #expect(result.text == "I walked to the harbor.")
        #expect(words(result) == ["I", "walked", "to", "the", "harbor"])
        #expect(result.words.map(\.start) == [0.2, 0.4, 0.9, 1.0, 1.1])
        #expect(result.words.last?.end == 1.8)
    }

    @Test("Trimming the transcript keeps timings on the right words")
    func trimmedLeadingWhitespace() {
        let result = TranscriptionResult(transcribed: spoken([("\n  Boats", 0...0.5), (" want attention.", 0.5...1.5), ("  ", nil)]))
        #expect(result.text == "Boats want attention.")
        #expect(words(result) == ["Boats", "want", "attention"])
        // One run spoken over two words gives both the run's time.
        #expect(result.words[1].start == 0.5 && result.words[2].end == 1.5)
    }

    @Test("A word split across runs spans all of them; untimed words are left out")
    func splitAndUntimedWords() {
        let result = TranscriptionResult(transcribed: spoken([("Land", 1...1.2), ("lord's", 1.2...1.5), (" window", nil)]))
        #expect(result.text == "Landlord's window")
        #expect(words(result) == ["Landlord's"])
        #expect(result.words[0].start == 1 && result.words[0].end == 1.5)
    }

    @Test("Start times never go backwards, so lookup stays correct")
    func monotonicStarts() {
        let result = TranscriptionResult(transcribed: spoken([("one", 2...2.5), (" two", 1...1.4), (" three", 3...3.5)]))
        #expect(result.words.map(\.start) == [2, 2, 3])
        #expect(result.words[1].end >= result.words[1].start)
    }

    @Test("Text with no timings still transcribes, just without follow-along")
    func noTimings() {
        let result = TranscriptionResult(transcribed: spoken([("Quiet morning.", nil)]))
        #expect(result.text == "Quiet morning.")
        #expect(result.words.isEmpty)
    }
}

@Suite("Finding the current word")
struct WordLookupTests {
    // "Hal laughed today": three words with a pause after the second.
    let timeline = WordTimeline([
        WordTiming(range: QuoteRange(location: 0, length: 3), start: 0.5, end: 0.8),
        WordTiming(range: QuoteRange(location: 4, length: 7), start: 0.8, end: 1.2),
        WordTiming(range: QuoteRange(location: 12, length: 5), start: 3.0, end: 3.4),
    ])

    @Test("Nothing is marked before the first word")
    func beforeFirstWord() {
        #expect(timeline.wordIndex(at: 0) == nil)
        #expect(timeline.wordIndex(at: 0.49) == nil)
    }

    @Test("The word being spoken is marked")
    func duringWords() {
        #expect(timeline.wordIndex(at: 0.5) == 0)
        #expect(timeline.wordIndex(at: 0.79) == 0)
        #expect(timeline.wordIndex(at: 0.8) == 1)
        #expect(timeline.wordIndex(at: 3.2) == 2)
    }

    @Test("The last word stays marked through a pause, and the mark ends with the speech")
    func pausesAndEnd() {
        #expect(timeline.wordIndex(at: 2.5) == 1)
        #expect(timeline.wordIndex(at: 3.4) == 2)
        #expect(timeline.wordIndex(at: 3.5) == nil)
    }

    @Test("A tapped position finds its word; spaces between words find none")
    func tappedOffsets() {
        #expect(timeline.wordIndex(atOffset: 0) == 0)
        #expect(timeline.wordIndex(atOffset: 3) == 0)
        #expect(timeline.wordIndex(atOffset: 6) == 1)
        #expect(timeline.wordIndex(atOffset: 16) == 2)
        #expect(WordTimeline([WordTiming(range: QuoteRange(location: 4, length: 3), start: 0, end: 1)]).wordIndex(atOffset: 2) == nil)
        #expect(timeline.wordIndex(atOffset: 40) == nil)
    }

    @Test("An entry without timings has an empty timeline")
    func emptyTimeline() {
        #expect(WordTimeline([]).wordIndex(at: 1) == nil)
        #expect(WordTimeline([]).wordIndex(atOffset: 0) == nil)
        #expect(Entry(audioFileName: "a.m4a").wordTimeline.isEmpty)
    }
}

@Suite("Storing word timings")
struct WordTimingStorageTests {
    @Test("New entries store word timings that point at their transcript's words")
    func newEntriesGetTimings() async throws {
        let text = "I repainted the blue boat on Saturday."
        let (journal, _) = try makeJournal(transcriber: FakeTranscriber([.success(text)]))
        let entry = try makeSavedEntry(in: journal)

        await journal.processPending()

        #expect(entry.transcript == text)
        #expect(entry.hasWordTimings)
        let marked = entry.wordTimeline.words.compactMap { $0.range.range(in: text).map { String(text[$0]) } }
        #expect(marked == ["I", "repainted", "the", "blue", "boat", "on", "Saturday"])
    }

    @Test("Timings survive closing and reopening the journal")
    func persists() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("UnfoldTests-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        let expected: [WordTiming]
        do {
            let (journal, _) = try makeJournal(
                transcriber: FakeTranscriber([.success("Ines left lemon curd on the doorstep.")]),
                container: try Persistence.makeContainer(url: url)
            )
            let entry = try makeSavedEntry(in: journal)
            await journal.processPending()
            expected = entry.wordTimeline.words
        }

        let reopened = try Persistence.makeContainer(url: url)
        let entry = try #require(try reopened.mainContext.fetch(FetchDescriptor<Entry>()).first)
        #expect(entry.wordTimeline.words == expected)
        #expect(expected.count == 7)
    }
}

/// The entry model as it shipped before word timings, to prove old journals open.
enum PreTimingsSchema {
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

@Suite("Migrating older journals")
struct TimingMigrationTests {
    @Test("A journal saved before word timings opens with every entry intact")
    func oldStoreOpens() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("UnfoldTests-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        let id = UUID()
        let transcript = "Hal says boats like Wren just want attention."
        let quote = QuoteLocator(transcript).locate("boats like Wren just want attention")!
        do {
            let old = try ModelContainer(
                for: PreTimingsSchema.Entry.self,
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
            )
            let entry = PreTimingsSchema.Entry(id: id, transcript: transcript)
            entry.analysisStatusRaw = AnalysisStatus.analyzed.rawValue
            entry.passages = [Passage(kind: .observation, quote: "boats like Wren just want attention", range: quote)]
            old.mainContext.insert(entry)
            try old.mainContext.save()
        }

        let container = try Persistence.makeContainer(url: url)
        let entry = try #require(try container.mainContext.fetch(FetchDescriptor<Entry>()).first)
        #expect(entry.id == id)
        #expect(entry.transcript == transcript)
        #expect(entry.status == .transcribed)
        #expect(entry.analysisStatus == .analyzed)
        #expect(entry.passages.first?.range == quote)
        #expect(!entry.hasWordTimings)
        #expect(entry.retranscription == nil)
    }
}

@Suite("Re-transcribing older entries")
struct RetranscribeTests {
    let oldText = "Old fictional transcript about the yard."
    let newText = "New fictional transcript about the yard and the shed."

    /// A transcribed, organized entry from before word timings existed.
    func olderEntry(in journal: Journal) throws -> Entry {
        let entry = try makeSavedEntry(in: journal)
        entry.transcript = oldText
        entry.status = .transcribed
        entry.analysisStatus = .analyzed
        entry.passages = [Passage(kind: .observation, quote: "the yard", range: QuoteLocator(oldText).locate("the yard")!)]
        try journal.context.save()
        return entry
    }

    @Test("Re-transcribing replaces the text, adds timings and organizes the entry again")
    func replacesAndReorganizes() async throws {
        let extractor = FakeExtractor()
        let (journal, transcriber) = try makeJournal(transcriber: FakeTranscriber([.success(newText)]), extractor: extractor)
        let entry = try olderEntry(in: journal)

        await journal.retranscribe(entry)

        #expect(transcriber.calls == [journal.audio.url(for: entry.audioFileName)])
        #expect(entry.transcript == newText)
        #expect(entry.hasWordTimings)
        #expect(entry.retranscription == nil)
        #expect(entry.passages.isEmpty)
        #expect(entry.analysisStatus == .analyzed)
        #expect(extractor.requests.map(\.text) == [newText])
    }

    @Test("A failed re-transcription leaves the transcript and its labels exactly as they were")
    func failureKeepsOldText() async throws {
        let (journal, _) = try makeJournal(transcriber: FakeTranscriber([.failure(TestFailure())]))
        let entry = try olderEntry(in: journal)
        let passages = entry.passages

        await journal.retranscribe(entry)

        #expect(entry.status == .transcribed)
        #expect(entry.transcript == oldText)
        #expect(entry.passages == passages)
        #expect(!entry.hasWordTimings)
        #expect(entry.retranscription == .failed)
        #expect(entry.retranscriptionFailureReason == "Simulated failure")
    }

    @Test("Re-transcribing cut off by a crash resumes on next launch, with the old text kept meanwhile")
    func resumesAfterCrash() async throws {
        let (journal, _) = try makeJournal(transcriber: FakeTranscriber([.success(newText)]))
        let entry = try olderEntry(in: journal)
        entry.retranscription = .running  // the app died here
        try journal.context.save()

        try journal.recoverInterruptedWork()
        #expect(entry.retranscription == .requested)
        #expect(entry.transcript == oldText)

        await journal.processPending()
        #expect(entry.transcript == newText)
        #expect(entry.hasWordTimings)
        #expect(entry.retranscription == nil)
    }

    @Test("An entry that keeps crashing re-transcription stops retrying and keeps its text")
    func crashLoopGuard() throws {
        let (journal, _) = try makeJournal()
        let entry = try olderEntry(in: journal)

        for _ in 0..<Journal.maxAutomaticAttempts {
            entry.retranscription = .running
            try journal.recoverInterruptedWork()
        }
        #expect(entry.retranscription == .failed)
        #expect(entry.retranscriptionFailureReason != nil)
        #expect(entry.transcript == oldText)
        #expect(entry.status == .transcribed)
    }

    @Test("Trying again after failures starts a fresh set of attempts")
    func manualRetry() async throws {
        let fake = FakeTranscriber(Array(repeating: .failure(TestFailure()), count: 3) + [.success(newText)])
        let (journal, _) = try makeJournal(transcriber: fake)
        let entry = try olderEntry(in: journal)

        await journal.retranscribe(entry)
        for _ in 0..<4 { await journal.processPending() }
        #expect(fake.calls.count == Journal.maxAutomaticAttempts)
        #expect(entry.retranscription == .failed)

        await journal.retranscribe(entry)
        #expect(entry.transcript == newText)
        #expect(entry.retranscription == nil)
    }

    @Test("Only transcribed entries can be re-transcribed")
    func onlyTranscribed() async throws {
        let (journal, transcriber) = try makeJournal(transcriber: FakeTranscriber([.failure(TestFailure())]))
        let entry = try makeSavedEntry(in: journal)
        await journal.processPending()
        #expect(entry.status == .failed)

        await journal.retranscribe(entry)
        #expect(entry.retranscription == nil)
        #expect(transcriber.calls.count == 1)
    }
}
