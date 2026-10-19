import Foundation
import Observation
import SwiftData

/// The journal's single source of truth: creates entries, runs transcription
/// in the background, and recovers work that was interrupted.
///
/// Order of safety: audio is written to disk first, the entry is saved
/// before any processing starts, and every processing step can be re-run.
@Observable
public final class Journal {
    public let container: ModelContainer
    public var context: ModelContext { container.mainContext }
    public let audio: AudioStore
    private let transcriber: any Transcribing

    /// Recordings shorter than this are treated as accidental taps.
    public static let minimumDuration: TimeInterval = 1
    /// Automatic attempts before an entry waits for a manual Retry.
    public static let maxAutomaticAttempts = 3

    public private(set) var isProcessing = false
    /// Hooks for the app to keep running briefly in the background while work is in progress.
    public var onProcessingStarted: (() -> Void)?
    public var onProcessingFinished: (() -> Void)?

    public init(container: ModelContainer, audio: AudioStore, transcriber: any Transcribing) {
        self.container = container
        self.audio = audio
        self.transcriber = transcriber
    }

    // MARK: Recording lifecycle

    /// Creates the entry before recording starts, so a crash mid-recording
    /// still leaves a record that recovery can find.
    public func beginEntry(at date: Date = .now) throws -> Entry {
        let entry = Entry(createdAt: date, audioFileName: audio.newFileName(), status: .recording)
        context.insert(entry)
        try context.save()
        return entry
    }

    /// Marks a finished recording as saved. Returns false if it was too short
    /// to keep and was removed.
    @discardableResult
    public func finishEntry(_ entry: Entry, duration: TimeInterval) throws -> Bool {
        guard duration >= Self.minimumDuration, audio.fileExists(entry.audioFileName) else {
            try delete(entry)
            return false
        }
        entry.duration = duration
        entry.status = .saved
        try context.save()
        return true
    }

    /// Removes an entry and its audio.
    public func delete(_ entry: Entry) throws {
        audio.delete(entry.audioFileName)
        context.delete(entry)
        try context.save()
    }

    /// Manual retry after automatic attempts ran out.
    public func retry(_ entry: Entry) async {
        guard entry.status == .failed else { return }
        entry.transcriptionAttempts = 0
        entry.failureReason = nil
        entry.status = .saved
        try? context.save()
        await processPending()
    }

    // MARK: Recovery

    /// Run once at launch, before any new recording starts. Puts every entry
    /// left mid-way by a crash or force-quit back into a state that can continue.
    public func recoverInterruptedWork() throws {
        for entry in try entries(withStatus: .recording) {
            if let duration = audio.playableDuration(of: entry.audioFileName),
               duration >= Self.minimumDuration {
                entry.duration = duration
                entry.status = .saved
            } else {
                entry.status = .interrupted
                entry.failureReason = "The app closed while recording and this audio couldn't be recovered."
            }
        }
        for entry in try entries(withStatus: .transcribing) {
            // Count the interrupted attempt so a file that crashes the
            // transcriber can't loop forever.
            entry.transcriptionAttempts += 1
            if entry.transcriptionAttempts >= Self.maxAutomaticAttempts {
                entry.status = .failed
                entry.failureReason = "Transcription was interrupted several times. Tap Retry to try again."
            } else {
                entry.status = .saved
            }
        }
        try context.save()

        let referenced = Set(try context.fetch(FetchDescriptor<Entry>()).map(\.audioFileName))
        audio.removeOrphans(keeping: referenced)
    }

    // MARK: Processing

    /// Transcribes every waiting entry, oldest first. Safe to call often;
    /// only one pass runs at a time.
    public func processPending() async {
        guard !isProcessing else { return }
        isProcessing = true
        onProcessingStarted?()
        defer {
            isProcessing = false
            onProcessingFinished?()
        }

        var triedThisPass = Set<UUID>()
        while let entry = nextWaitingEntry(excluding: triedThisPass) {
            triedThisPass.insert(entry.id)
            await transcribe(entry)
        }
    }

    private func transcribe(_ entry: Entry) async {
        entry.status = .transcribing
        try? context.save()
        do {
            let text = try await transcriber.transcribe(fileURL: audio.url(for: entry.audioFileName))
            entry.transcript = text
            entry.failureReason = nil
            entry.status = .transcribed
        } catch {
            entry.transcriptionAttempts += 1
            entry.failureReason = error.localizedDescription
            entry.status = .failed
        }
        try? context.save()
    }

    private func nextWaitingEntry(excluding tried: Set<UUID>) -> Entry? {
        let saved = EntryStatus.saved.rawValue
        let failed = EntryStatus.failed.rawValue
        let limit = Self.maxAutomaticAttempts
        let descriptor = FetchDescriptor<Entry>(
            predicate: #Predicate {
                $0.statusRaw == saved || ($0.statusRaw == failed && $0.transcriptionAttempts < limit)
            },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        let candidates = (try? context.fetch(descriptor)) ?? []
        return candidates.first { !tried.contains($0.id) }
    }

    private func entries(withStatus status: EntryStatus) throws -> [Entry] {
        let raw = status.rawValue
        return try context.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.statusRaw == raw }))
    }
}
