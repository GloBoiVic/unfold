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

    public var status: EntryStatus {
        get { EntryStatus(rawValue: statusRaw) ?? .saved }
        set { statusRaw = newValue.rawValue }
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
