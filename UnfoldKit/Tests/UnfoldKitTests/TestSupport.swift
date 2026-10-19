import AVFoundation
import Foundation
import SwiftData
@testable import UnfoldKit

/// Stands in for the speech model so pipeline tests are fast and deterministic.
final class FakeTranscriber: Transcribing {
    var results: [Result<String, Error>]
    private(set) var calls: [URL] = []

    init(_ results: [Result<String, Error>] = []) {
        self.results = results
    }

    func transcribe(fileURL: URL) async throws -> String {
        calls.append(fileURL)
        let result = results.isEmpty ? .success("Fictional transcript.") : results.removeFirst()
        return try result.get()
    }
}

struct TestFailure: LocalizedError {
    var errorDescription: String? { "Simulated failure" }
}

/// A fresh journal with an in-memory database and a temporary audio folder.
func makeJournal(transcriber: FakeTranscriber = FakeTranscriber()) throws -> (Journal, FakeTranscriber) {
    let container = try Persistence.makeContainer(inMemory: true)
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("UnfoldTests-\(UUID().uuidString)", isDirectory: true)
    let audio = try AudioStore(directory: folder)
    let journal = Journal(container: container, audio: audio, transcriber: transcriber)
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
