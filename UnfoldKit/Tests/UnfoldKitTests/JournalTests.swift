import Foundation
import SwiftData
import Testing
@testable import UnfoldKit

@Suite("Capture and storage")
struct CaptureTests {
    @Test("Two recordings on the same day stay separate entries")
    func independentEntries() async throws {
        let (journal, _) = try makeJournal()
        let morning = Date(timeIntervalSince1970: 1_760_000_000)
        let evening = morning.addingTimeInterval(8 * 3600)

        for date in [morning, evening] {
            let entry = try journal.beginEntry(at: date)
            try writeAudio(seconds: 2, to: journal.audio.url(for: entry.audioFileName))
            #expect(try journal.finishEntry(entry, duration: 2))
        }

        let entries = try journal.context.fetch(FetchDescriptor<Entry>(sortBy: [SortDescriptor(\.createdAt)]))
        #expect(entries.count == 2)
        #expect(entries[0].audioFileName != entries[1].audioFileName)
        #expect(entries.allSatisfy { $0.status == .saved })
    }

    @Test("The entry exists before recording starts")
    func entrySavedBeforeRecording() throws {
        let (journal, _) = try makeJournal()
        let entry = try journal.beginEntry()
        #expect(entry.status == .recording)
        #expect(try journal.context.fetchCount(FetchDescriptor<Entry>()) == 1)
    }

    @Test("Accidental taps under a second are discarded")
    func shortRecordingDiscarded() throws {
        let (journal, _) = try makeJournal()
        let entry = try journal.beginEntry()
        let url = journal.audio.url(for: entry.audioFileName)
        try writeAudio(seconds: 0.4, to: url)

        #expect(try journal.finishEntry(entry, duration: 0.4) == false)
        #expect(try journal.context.fetchCount(FetchDescriptor<Entry>()) == 0)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test("Deleting an entry deletes its audio")
    func deleteRemovesAudio() throws {
        let (journal, _) = try makeJournal()
        let entry = try journal.beginEntry()
        let url = journal.audio.url(for: entry.audioFileName)
        try writeAudio(seconds: 2, to: url)
        try journal.finishEntry(entry, duration: 2)

        try journal.delete(entry)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try journal.context.fetchCount(FetchDescriptor<Entry>()) == 0)
    }
}

@Suite("Transcription pipeline")
struct PipelineTests {
    @Test("Saved entries are transcribed oldest first")
    func transcribesInOrder() async throws {
        let fake = FakeTranscriber([.success("First fictional entry."), .success("Second fictional entry.")])
        let (journal, _) = try makeJournal(transcriber: fake)
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        var entries: [Entry] = []
        for offset in [0.0, 60] {
            let entry = try journal.beginEntry(at: start.addingTimeInterval(offset))
            try writeAudio(seconds: 2, to: journal.audio.url(for: entry.audioFileName))
            try journal.finishEntry(entry, duration: 2)
            entries.append(entry)
        }

        await journal.processPending()

        #expect(entries[0].transcript == "First fictional entry.")
        #expect(entries[1].transcript == "Second fictional entry.")
        #expect(entries.allSatisfy { $0.status == .transcribed })
    }

    @Test("A failure keeps the audio and records why")
    func failureKeepsAudio() async throws {
        let fake = FakeTranscriber([.failure(TestFailure())])
        let (journal, _) = try makeJournal(transcriber: fake)
        let entry = try journal.beginEntry()
        let url = journal.audio.url(for: entry.audioFileName)
        try writeAudio(seconds: 2, to: url)
        try journal.finishEntry(entry, duration: 2)

        await journal.processPending()

        #expect(entry.status == .failed)
        #expect(entry.failureReason == "Simulated failure")
        #expect(entry.transcriptionAttempts == 1)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test("Failed entries retry automatically, then wait for a manual retry")
    func retryLimit() async throws {
        let fake = FakeTranscriber(Array(repeating: .failure(TestFailure()), count: 3) + [.success("Recovered.")])
        let (journal, _) = try makeJournal(transcriber: fake)
        let entry = try journal.beginEntry()
        try writeAudio(seconds: 2, to: journal.audio.url(for: entry.audioFileName))
        try journal.finishEntry(entry, duration: 2)

        for _ in 0..<5 { await journal.processPending() }
        #expect(fake.calls.count == Journal.maxAutomaticAttempts)
        #expect(entry.status == .failed)

        await journal.retry(entry)
        #expect(entry.status == .transcribed)
        #expect(entry.transcript == "Recovered.")
    }
}

@Suite("Recovery after interruption")
struct RecoveryTests {
    @Test("Transcription cut off by a crash resumes on next launch")
    func resumesTranscription() async throws {
        let (journal, _) = try makeJournal()
        let entry = try journal.beginEntry()
        try writeAudio(seconds: 2, to: journal.audio.url(for: entry.audioFileName))
        try journal.finishEntry(entry, duration: 2)
        entry.status = .transcribing  // the app died here

        try journal.recoverInterruptedWork()
        #expect(entry.status == .saved)

        await journal.processPending()
        #expect(entry.status == .transcribed)
    }

    @Test("A recording cut off by a crash is kept if the audio is readable")
    func recoversReadableRecording() throws {
        let (journal, _) = try makeJournal()
        let entry = try journal.beginEntry()
        try writeAudio(seconds: 3, to: journal.audio.url(for: entry.audioFileName))

        try journal.recoverInterruptedWork()
        #expect(entry.status == .saved)
        #expect(abs(entry.duration - 3) < 0.2)
    }

    @Test("An unreadable cut-off recording is marked interrupted, not silently dropped")
    func marksUnreadableRecording() throws {
        let (journal, _) = try makeJournal()
        let entry = try journal.beginEntry()
        try writeCorruptAudio(to: journal.audio.url(for: entry.audioFileName))

        try journal.recoverInterruptedWork()
        #expect(entry.status == .interrupted)
        #expect(entry.failureReason != nil)
    }

    @Test("A file that keeps crashing transcription stops auto-retrying")
    func crashLoopGuard() throws {
        let (journal, _) = try makeJournal()
        let entry = try journal.beginEntry()
        try writeAudio(seconds: 2, to: journal.audio.url(for: entry.audioFileName))
        try journal.finishEntry(entry, duration: 2)

        for _ in 0..<Journal.maxAutomaticAttempts {
            entry.status = .transcribing
            try journal.recoverInterruptedWork()
        }
        #expect(entry.status == .failed)
    }

    @Test("Audio files with no entry are cleaned up; entries' audio is kept")
    func orphanCleanup() throws {
        let (journal, _) = try makeJournal()
        let entry = try journal.beginEntry()
        let kept = journal.audio.url(for: entry.audioFileName)
        try writeAudio(seconds: 2, to: kept)
        try journal.finishEntry(entry, duration: 2)
        let orphan = journal.audio.url(for: "orphan.m4a")
        try writeAudio(seconds: 1, to: orphan)

        try journal.recoverInterruptedWork()
        #expect(FileManager.default.fileExists(atPath: kept.path))
        #expect(!FileManager.default.fileExists(atPath: orphan.path))
    }
}
