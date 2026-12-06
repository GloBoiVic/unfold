import Foundation
import SwiftData

/// Where an entry is in the capture pipeline.
public enum EntryStatus: String, Codable, Sendable, CaseIterable {
    /// Audio is being written right now.
    case recording
    /// Audio is safely on disk and waiting to be transcribed.
    case saved
    case transcribing
    case transcribed
    /// Transcription failed; `failureReason` says why. The audio is kept.
    case failed
    /// The app stopped mid-recording and the audio could not be recovered.
    case interrupted
}

/// An optional second transcription of a transcribed entry, to add word
/// timings. The current transcript stays until a new one is ready.
public enum RetranscriptionStatus: String, Codable, Sendable, CaseIterable {
    case requested
    case running
    /// Didn't finish; `retranscriptionFailureReason` says why. The transcript is unchanged.
    case failed
}

/// One recording. Every recording is its own entry, even several on the same day.
@Model
public final class Entry {
    @Attribute(.unique) public var id: UUID
    public var createdAt: Date
    public var audioFileName: String
    public var duration: TimeInterval
    public var transcript: String?
    /// Stored as text so new states can be added without migrating data.
    public var statusRaw: String
    public var failureReason: String?
    public var transcriptionAttempts: Int

    // Follow-along (round 2). Optional or defaulted so existing journals migrate in place.
    /// Word timings for `transcript`, as JSON. Stored outside the row so the
    /// journal list doesn't load them. Nil for entries transcribed before timings.
    @Attribute(.externalStorage) public var wordTimingsData: Data?
    /// Stored as text, like `statusRaw`. Nil when no re-transcription was asked for.
    public var retranscriptionRaw: String?
    public var retranscriptionAttempts: Int = 0
    public var retranscriptionFailureReason: String?

    // Summary (round 3). Optional or defaulted so existing journals migrate in place.
    /// A few sentences by the on-device model. The transcript is never changed.
    public var summary: String?
    /// Stored as text, like `statusRaw`.
    public var summaryStatusRaw: String = SummaryStatus.pending.rawValue
    public var summaryAttempts: Int = 0
    public var summaryFailureReason: String?
    /// Part of the entry was declined by the model and isn't in the summary.
    public var summaryIsPartial: Bool = false

    // Summaries on request (round 4). Defaults to false, so entries from
    // before this are never summarized without being asked.
    /// The person asked for a summary of this entry.
    public var summaryRequested: Bool = false

    public var status: EntryStatus {
        get { EntryStatus(rawValue: statusRaw) ?? .saved }
        set { statusRaw = newValue.rawValue }
    }

    public var summaryStatus: SummaryStatus {
        get { SummaryStatus(rawValue: summaryStatusRaw) ?? .pending }
        set { summaryStatusRaw = newValue.rawValue }
    }

    public var retranscription: RetranscriptionStatus? {
        get { retranscriptionRaw.flatMap(RetranscriptionStatus.init(rawValue:)) }
        set { retranscriptionRaw = newValue?.rawValue }
    }

    public var hasWordTimings: Bool { wordTimingsData != nil }

    /// A new transcript is on its way and will replace the current one,
    /// including a failed attempt that will be retried by itself.
    public var isRetranscribing: Bool {
        switch retranscription {
        case .requested, .running: true
        case .failed: retranscriptionAttempts < Journal.maxAutomaticAttempts
        case nil: false
        }
    }

    /// Decodes the stored timings. Empty when there are none or they can't be read.
    public var wordTimeline: WordTimeline {
        guard let data = wordTimingsData,
              let words = try? JSONDecoder().decode([WordTiming].self, from: data)
        else { return WordTimeline([]) }
        return WordTimeline(words)
    }

    /// Replaces the transcript and its timings together. A summary came from
    /// the old text, so it is cleared; the person can ask for a new one.
    /// Anything else derived from the transcript should be reset here too.
    func replaceTranscript(with result: TranscriptionResult) {
        transcript = result.text
        wordTimingsData = try? JSONEncoder().encode(result.words)
        resetSummary()
        summaryRequested = false
    }

    /// Clears the summary and its progress, keeping whether one was requested.
    func resetSummary() {
        summary = nil
        summaryStatus = .pending
        summaryAttempts = 0
        summaryFailureReason = nil
        summaryIsPartial = false
    }

    public init(
        id: UUID = UUID(),
        createdAt: Date = .now,
        audioFileName: String,
        duration: TimeInterval = 0,
        status: EntryStatus = .recording
    ) {
        self.id = id
        self.createdAt = createdAt
        self.audioFileName = audioFileName
        self.duration = duration
        self.transcript = nil
        self.statusRaw = status.rawValue
        self.failureReason = nil
        self.transcriptionAttempts = 0
    }
}
