import AVFoundation
import Foundation
import SwiftData
import Testing
@testable import UnfoldKit

/// Stands in for the speech model so pipeline tests are fast and deterministic.
final class FakeTranscriber: Transcribing {
    var results: [Result<String, Error>]
    private(set) var calls: [URL] = []

    init(_ results: [Result<String, Error>] = []) {
        self.results = results
    }

    func transcribe(fileURL: URL) async throws -> TranscriptionResult {
        calls.append(fileURL)
        let result = results.isEmpty ? .success("Fictional transcript.") : results.removeFirst()
        return evenlyTimed(try result.get())
    }
}

/// Half a second per word, like a slow, steady speaker.
func evenlyTimed(_ text: String) -> TranscriptionResult {
    let words = QuoteLocator.words(in: text).enumerated().map { index, word in
        WordTiming(range: QuoteRange(word.range, in: text), start: Double(index) * 0.5, end: Double(index) * 0.5 + 0.4)
    }
    return TranscriptionResult(text: text, words: words)
}

/// Stands in for the on-device model's summaries. By default it echoes the
/// first sentence of what it is given, which is always faithful.
final class FakeSummarizer: Summarizing {
    var sectionTokenBudget = 400
    var modelAvailability: ModelAvailability = .available
    var onSummarize: (SummaryRequest) throws -> String = { request in
        let first = Sectioning.sentenceRanges(in: request.text).first
        return first.flatMap { QuoteLocator(request.text).substring($0) } ?? request.text
    }
    private(set) var requests: [SummaryRequest] = []

    func availability() -> ModelAvailability { modelAvailability }

    /// One token per word keeps sectioning easy to reason about in tests.
    func tokenCount(for text: String) async -> Int { QuoteLocator.wordCount(text) }

    func summarize(_ request: SummaryRequest) async throws -> String {
        requests.append(request)
        return try onSummarize(request)
    }
}

struct TestFailure: LocalizedError {
    var errorDescription: String? { "Simulated failure" }
}

/// A fresh journal with an in-memory database and a temporary audio folder.
func makeJournal(
    transcriber: FakeTranscriber = FakeTranscriber(),
    summarizer: FakeSummarizer = FakeSummarizer(),
    container: ModelContainer? = nil
) throws -> (Journal, FakeTranscriber) {
    let container = try container ?? Persistence.makeContainer(inMemory: true)
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("UnfoldTests-\(UUID().uuidString)", isDirectory: true)
    let audio = try AudioStore(directory: folder)
    let journal = Journal(container: container, audio: audio, transcriber: transcriber, summarizer: summarizer)
    return (journal, transcriber)
}

/// Writes a real, readable AAC file of the given length (a quiet tone).
func writeAudio(seconds: Double, to url: URL) throws {
    let sampleRate = 44_100.0
    let settings: [String: Any] = [
        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
        AVSampleRateKey: sampleRate,
        AVNumberOfChannelsKey: 1,
    ]
    let file = try AVAudioFile(forWriting: url, settings: settings)
    let format = file.processingFormat
    let frames = AVAudioFrameCount(seconds * sampleRate)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
    buffer.frameLength = frames
    let samples = buffer.floatChannelData![0]
    for i in 0..<Int(frames) {
        samples[i] = 0.1 * sinf(Float(i) * 2 * .pi * 440 / Float(sampleRate))
    }
    try file.write(from: buffer)
}

/// Simulates a recording that was cut off before the file was finalized.
func writeCorruptAudio(to url: URL) throws {
    try Data(repeating: 0x2A, count: 2_048).write(to: url)
}

/// A saved entry with audio on disk, ready for the pipeline.
func makeSavedEntry(in journal: Journal, at date: Date = .now) throws -> Entry {
    let entry = try journal.beginEntry(at: date)
    try writeAudio(seconds: 2, to: journal.audio.url(for: entry.audioFileName))
    try journal.finishEntry(entry, duration: 2)
    return entry
}

/// The fictional test journal: transcripts for the summary evaluation.
struct TestJournalFile: Decodable, Sendable {
    struct Entry: Decodable, Sendable {
        let id: String
        let recordedAt: String
        let transcript: String
    }

    let entries: [Entry]

    static func load() throws -> TestJournalFile {
        let url = try #require(Bundle.module.url(forResource: "TestJournal", withExtension: "json"))
        return try JSONDecoder().decode(TestJournalFile.self, from: Data(contentsOf: url))
    }

    func entry(_ id: String) -> Entry? { entries.first { $0.id == id } }
}
