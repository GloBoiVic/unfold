import Foundation
import SwiftData
import Testing
@testable import UnfoldKit

private let fictionalTranscript = "I repainted the garden gate this morning. Maybe I'll ask Ana about the hedge."

/// Finds the repainting action and a garden theme in any section.
private func gardenExtractor() -> FakeExtractor {
    FakeExtractor { request in
        SectionCandidates(
            passages: request.text.contains("repainted")
                ? [CandidatePassage(quote: "I repainted the garden gate", kind: .reportedAction)] : [],
            themes: request.text.contains("garden") ? [CandidateTheme(name: "garden", quote: "the garden gate")] : []
        )
    }
}

@Suite("Organizing pipeline")
struct OrganizingPipelineTests {
    @Test("A transcribed entry is organized automatically and keeps its passages, themes and version")
    func organizesAfterTranscription() async throws {
        let extractor = gardenExtractor()
        extractor.analysisVersion = 4
        let (journal, _) = try makeJournal(transcriber: FakeTranscriber([.success(fictionalTranscript)]), extractor: extractor)
        let entry = try makeSavedEntry(in: journal)

        await journal.processPending()

        #expect(entry.status == .transcribed)
        #expect(entry.analysisStatus == .analyzed)
        #expect(entry.passages.map(\.quote) == ["I repainted the garden gate"])
        #expect(entry.passages.first?.kind == .reportedAction)
        #expect(entry.themes.map(\.name) == ["Garden"])
        #expect(entry.analysisVersion == 4)
        #expect(entry.analyzedAt != nil)
    }

    @Test("Existing theme names are offered to the model, most frequent first")
    func existingThemesOffered() async throws {
        let extractor = gardenExtractor()
        let (journal, _) = try makeJournal(extractor: extractor)
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        for (offset, names) in [["Money", "Garden"], ["Garden"], ["Work"]].enumerated() {
            let entry = try makeSavedEntry(in: journal, at: start.addingTimeInterval(Double(offset)))
            entry.status = .transcribed
            entry.transcript = "Fictional words."
            entry.analysisStatus = .analyzed
            entry.themes = names.map { EntryTheme(name: $0, quote: "Fictional", range: QuoteRange(location: 0, length: 9)) }
        }
        let fresh = try makeSavedEntry(in: journal, at: start.addingTimeInterval(10))
        extractor.onExtract = { _ in SectionCandidates() }

        await journal.processPending()

        #expect(fresh.analysisStatus == .analyzed)
        #expect(extractor.requests.last?.existingThemes == ["Garden", "Money", "Work"])
    }

    @Test("When the on-device model is unavailable, entries wait without using attempts, then resume")
    func waitsForModel() async throws {
        let extractor = gardenExtractor()
        extractor.modelAvailability = .unavailable("Turn on Apple Intelligence.")
        let (journal, _) = try makeJournal(transcriber: FakeTranscriber([.success(fictionalTranscript)]), extractor: extractor)
        let entry = try makeSavedEntry(in: journal)

        await journal.processPending()
        #expect(entry.status == .transcribed)
        #expect(entry.analysisStatus == .waitingForModel)
        #expect(entry.analysisFailureReason == "Turn on Apple Intelligence.")
        #expect(entry.analysisAttempts == 0)
        #expect(journal.hasEntriesWaitingForModel)
        #expect(extractor.requests.isEmpty)

        extractor.modelAvailability = .available
        await journal.processPending()
        #expect(entry.analysisStatus == .analyzed)
        #expect(!journal.hasEntriesWaitingForModel)
    }

    @Test("If the model goes away mid-run, the entry waits for it instead of failing")
    func modelGoesAway() async throws {
        let extractor = FakeExtractor { _ in throw ExtractionError.modelUnavailable("Model removed.") }
        let (journal, _) = try makeJournal(extractor: extractor)
        let entry = try makeSavedEntry(in: journal)

        await journal.processPending()
        #expect(entry.analysisStatus == .waitingForModel)
        #expect(entry.analysisAttempts == 0)
    }

    @Test("A busy model (for example, the app went to the background) puts the entry back without using an attempt")
    func busyModel() async throws {
        let extractor = FakeExtractor { _ in throw ExtractionError.busy }
        let (journal, _) = try makeJournal(extractor: extractor)
        let entry = try makeSavedEntry(in: journal)

        await journal.processPending()
        #expect(entry.analysisStatus == .pending)
        #expect(entry.analysisAttempts == 0)
    }

    @Test("Organizing failures retry automatically, then wait for a manual Retry; the transcript is untouched")
    func retryLimit() async throws {
        var failuresLeft = Journal.maxAutomaticAttempts
        let extractor = FakeExtractor { _ in
            if failuresLeft > 0 {
                failuresLeft -= 1
                throw TestFailure()
            }
            return SectionCandidates()
        }
        let (journal, _) = try makeJournal(transcriber: FakeTranscriber([.success(fictionalTranscript)]), extractor: extractor)
        let entry = try makeSavedEntry(in: journal)

        for _ in 0..<5 { await journal.processPending() }
        #expect(extractor.requests.count == Journal.maxAutomaticAttempts)
        #expect(entry.analysisStatus == .failed)
        #expect(entry.analysisFailureReason == "Simulated failure")
        #expect(entry.status == .transcribed)
        #expect(entry.transcript == fictionalTranscript)

        await journal.retryAnalysis(entry)
        #expect(entry.analysisStatus == .analyzed)
    }

    @Test("An entry the model partly declines is still organized and says it is partial")
    func partlyDeclined() async throws {
        let extractor = FakeExtractor { request in
            if request.text.contains("hedge") { throw ExtractionError.declined }
            return SectionCandidates(passages: [CandidatePassage(quote: "I repainted the garden gate", kind: .reportedAction)])
        }
        let (journal, _) = try makeJournal(transcriber: FakeTranscriber([.success(fictionalTranscript)]), extractor: extractor)
        let entry = try makeSavedEntry(in: journal)

        await journal.processPending()
        #expect(entry.analysisStatus == .analyzed)
        #expect(entry.passages.count == 1)
        #expect(entry.declinedSectionCount == 1)
    }

    @Test("A new recording is transcribed before a backlog of organizing")
    func transcriptionFirst() async throws {
        var order: [String] = []
        let transcriber = FakeTranscriber([.success("Newer fictional entry.")])
        let extractor = FakeExtractor { request in
            order.append("\(transcriber.calls.count) transcribed, organize: \(request.text)")
            return SectionCandidates()
        }
        let (journal, _) = try makeJournal(transcriber: transcriber, extractor: extractor)
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        let older = try makeSavedEntry(in: journal, at: start)
        older.status = .transcribed
        older.transcript = "Older fictional entry."
        let newer = try makeSavedEntry(in: journal, at: start.addingTimeInterval(60))

        await journal.processPending()
        #expect(transcriber.calls.count == 1)
        #expect(order == ["1 transcribed, organize: Older fictional entry.", "1 transcribed, organize: Newer fictional entry."])
        #expect(newer.analysisStatus == .analyzed)
    }

    @Test("Deleting an entry while it is being organized is safe")
    func deletedMidway() async throws {
        let (journal, _) = try makeJournal(extractor: FakeExtractor())
        let entry = try makeSavedEntry(in: journal)
        entry.status = .transcribed
        entry.transcript = fictionalTranscript
        let extractor = FakeExtractor { _ in
            try journal.delete(entry)
            return SectionCandidates(passages: [CandidatePassage(quote: "I repainted the garden gate", kind: .reportedAction)])
        }
        let other = Journal(container: journal.container, audio: journal.audio, transcriber: FakeTranscriber(), extractor: extractor, summarizer: FakeSummarizer())

        await other.processPending()
        #expect(try journal.context.fetchCount(FetchDescriptor<Entry>()) == 0)
    }
}

@Suite("Organizing recovery")
struct OrganizingRecoveryTests {
    @Test("Organizing cut off by a crash resumes on next launch")
    func resumes() async throws {
        let (journal, _) = try makeJournal(extractor: gardenExtractor())
        let entry = try makeSavedEntry(in: journal)
        entry.status = .transcribed
        entry.transcript = fictionalTranscript
        entry.analysisStatus = .analyzing  // the app died here

        try journal.recoverInterruptedWork()
        #expect(entry.analysisStatus == .pending)
        #expect(entry.analysisAttempts == 1)

        await journal.processPending()
        #expect(entry.analysisStatus == .analyzed)
    }

    @Test("An entry that keeps crashing organizing stops auto-retrying")
    func crashLoopGuard() throws {
        let (journal, _) = try makeJournal()
        let entry = try makeSavedEntry(in: journal)
        entry.status = .transcribed
        entry.transcript = fictionalTranscript

        for _ in 0..<Journal.maxAutomaticAttempts {
            entry.analysisStatus = .analyzing
            try journal.recoverInterruptedWork()
        }
        #expect(entry.analysisStatus == .failed)
        #expect(entry.analysisFailureReason != nil)
    }

    @Test("Entries organized by an older version are organized again, keeping old results until replaced")
    func outdatedVersionReanalyzed() async throws {
        let extractor = gardenExtractor()
        extractor.analysisVersion = 2
        let (journal, _) = try makeJournal(extractor: extractor)
        let entry = try makeSavedEntry(in: journal)
        entry.status = .transcribed
        entry.transcript = fictionalTranscript
        entry.analysisStatus = .analyzed
        entry.analysisVersion = 1
        entry.themes = [EntryTheme(name: "Old theme", quote: "garden", range: QuoteRange(location: 0, length: 6))]

        try journal.recoverInterruptedWork()
        #expect(entry.analysisStatus == .pending)
        #expect(entry.themes.map(\.name) == ["Old theme"])

        await journal.processPending()
        #expect(entry.analysisVersion == 2)
        #expect(entry.themes.map(\.name) == ["Garden"])
    }

    @Test("Organized results survive closing and reopening the journal")
    func persists() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("UnfoldTests-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let (journal, _) = try makeJournal(
                transcriber: FakeTranscriber([.success(fictionalTranscript)]),
                extractor: gardenExtractor(),
                container: try Persistence.makeContainer(url: url)
            )
            _ = try makeSavedEntry(in: journal)
            await journal.processPending()
        }

        let reopened = try Persistence.makeContainer(url: url)
        let entry = try #require(try reopened.mainContext.fetch(FetchDescriptor<Entry>()).first)
        #expect(entry.analysisStatus == .analyzed)
        let passage = try #require(entry.passages.first)
        #expect(passage.kind == .reportedAction)
        #expect(passage.range.range(in: fictionalTranscript).map { String(fictionalTranscript[$0]) } == passage.quote)
        #expect(entry.themes.map(\.name) == ["Garden"])
    }
}
