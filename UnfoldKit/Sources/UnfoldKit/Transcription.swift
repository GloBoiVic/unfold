import AVFoundation
import Foundation
import Speech

/// Turns a saved recording into text.
public protocol Transcribing {
    func transcribe(fileURL: URL) async throws -> String
}

public enum TranscriptionError: LocalizedError, Equatable {
    case languageNotSupported
    case speechModelNotDownloaded
    case nothingHeard

    public var errorDescription: String? {
        switch self {
        case .languageNotSupported:
            "This iPhone's language isn't supported for on-device transcription yet."
        case .speechModelNotDownloaded:
            "The on-device speech model isn't downloaded yet. Connect to the internet once so iOS can download it, then tap Retry. Your recording is safe."
        case .nothingHeard:
            "No speech was detected in this recording."
        }
    }
}

/// On-device transcription with Apple's SpeechAnalyzer (iOS 26 and later).
/// Audio is read from the saved file and never leaves the device.
///
/// Adapted from DailyVox's SpeechTranscriber (MIT license, see THIRD_PARTY_NOTICES.md).
public struct SpeechAnalyzerTranscriber: Transcribing {
    public init() {}

    /// The device's language if supported, otherwise US English.
    public static func supportedLocale() async -> Locale? {
        if let locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current) {
            return locale
        }
        return await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US"))
    }

    /// Whether the speech model for this language is on the device.
    public static func modelStatus() async -> AssetInventory.Status? {
        guard let locale = await supportedLocale() else { return nil }
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        return await AssetInventory.status(forModules: [module])
    }

    public func transcribe(fileURL: URL) async throws -> String {
        guard let locale = await Self.supportedLocale() else {
            throw TranscriptionError.languageNotSupported
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        try await Self.ensureModelInstalled(for: transcriber)

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let file = try AVAudioFile(forReading: fileURL)

        // Collect finished segments while the analyzer works through the file.
        let collector = Task {
            var text = AttributedString()
            for try await result in transcriber.results where result.isFinal {
                text.append(result.text)
            }
            return text
        }

        if let end = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }

        let text = String(try await collector.value.characters)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw TranscriptionError.nothingHeard }
        return text
    }

    /// The model is a one-time download from Apple. It contains no user data.
    private static func ensureModelInstalled(for transcriber: SpeechTranscriber) async throws {
        switch await AssetInventory.status(forModules: [transcriber]) {
        case .installed:
            return
        case .supported, .downloading:
            do {
                if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                    try await request.downloadAndInstall()
                }
            } catch {
                throw TranscriptionError.speechModelNotDownloaded
            }
        case .unsupported:
            throw TranscriptionError.languageNotSupported
        @unknown default:
            throw TranscriptionError.languageNotSupported
        }
    }
}
