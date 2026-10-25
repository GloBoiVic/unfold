import Foundation

/// What a shared entry looks like as a file. Only the person's own words go in:
/// date, time, length and the raw transcript. The on-device summary and
/// everything Unfold noticed stay out, so an agent never mistakes the AI's
/// wording for the person's.
nonisolated public enum EntryExport {
    /// The Markdown text for one entry.
    public static func markdown(
        createdAt: Date,
        duration: TimeInterval,
        status: EntryStatus,
        transcript: String?,
        failureReason: String? = nil,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let day = createdAt.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: locale, timeZone: timeZone))
        let time = createdAt.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone))

        var text = """
        # Unfold voice note

        - Date: \(day)
        - Time: \(time)
        - Length: \(lengthText(duration))

        ## Transcript


        """
        text += body(status: status, transcript: transcript, failureReason: failureReason)
        return text + "\n"
    }

    public static func markdown(for entry: Entry, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        markdown(
            createdAt: entry.createdAt,
            duration: entry.duration,
            status: entry.status,
            transcript: entry.transcript,
            failureReason: entry.failureReason,
            locale: locale,
            timeZone: timeZone
        )
    }

    /// "42 sec", "3 min 12 sec", "1 hr 2 min 10 sec".
    public static func lengthText(_ duration: TimeInterval) -> String {
        let total = max(0, Int(duration.rounded(.down)))
        let hours = total / 3600, minutes = (total % 3600) / 60, seconds = total % 60
        var parts: [String] = []
        if hours > 0 { parts.append("\(hours) hr") }
        if minutes > 0 { parts.append("\(minutes) min") }
        if seconds > 0 || parts.isEmpty { parts.append("\(seconds) sec") }
        return parts.joined(separator: " ")
    }

    /// "Unfold 2026-10-24 14-32-07", from the recording time only, so no journal
    /// text ends up in a file name. Seconds keep two notes in one minute apart.
    public static func baseFileName(createdAt: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return "Unfold " + formatter.string(from: createdAt)
    }

    /// The transcript goes in unchanged. Entries without one say why in the file.
    private static func body(status: EntryStatus, transcript: String?, failureReason: String?) -> String {
        if let transcript, !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return transcript
        }
        switch status {
        case .failed:
            let reason = failureReason.map { " \($0)" } ?? ""
            return "Unfold couldn't transcribe this recording.\(reason)"
        case .interrupted:
            return "This recording was interrupted and could not be recovered."
        case .recording, .saved, .transcribing:
            return "This recording has not been transcribed yet."
        case .transcribed:
            return "No words were found in this recording."
        }
    }
}

/// The files for one share, written to a temporary folder. Call `cleanUp()`
/// when the share sheet is done with them.
nonisolated public struct PreparedExport: Sendable {
    public let folder: URL
    public let transcriptURL: URL
    public let audioURL: URL?

    /// In the order they are shared.
    public var files: [URL] { [transcriptURL] + (audioURL.map { [$0] } ?? []) }

    public func cleanUp() {
        try? FileManager.default.removeItem(at: folder)
    }
}

/// Writes export files to the system temporary folder, never to the Recordings
/// folder. Temporary files aren't in iPhone backups; the folder is also marked
/// as excluded in case that ever changes.
public struct EntryExporter: Sendable {
    public let root: URL

    public init(root: URL = EntryExporter.defaultRoot) {
        self.root = root
    }

    public static var defaultRoot: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("UnfoldExports", isDirectory: true)
    }

    /// Writes the transcript file and, if asked and the recording exists, a copy
    /// of the audio. The recording itself is never moved or changed.
    public func prepare(
        _ entry: Entry,
        audio: AudioStore,
        includeAudio: Bool,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) throws -> PreparedExport {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        var rootURL = root
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        try? rootURL.setResourceValues(excluded)

        // One folder per share, so two shares never overwrite each other.
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let base = EntryExport.baseFileName(createdAt: entry.createdAt, timeZone: timeZone)
            let transcriptURL = folder.appendingPathComponent(base + ".md")
            let text = EntryExport.markdown(for: entry, locale: locale, timeZone: timeZone)
            try text.write(to: transcriptURL, atomically: true, encoding: .utf8)

            var audioURL: URL?
            if includeAudio, audio.fileExists(entry.audioFileName) {
                let copy = folder.appendingPathComponent(base + ".m4a")
                try fileManager.copyItem(at: audio.url(for: entry.audioFileName), to: copy)
                audioURL = copy
            }
            return PreparedExport(folder: folder, transcriptURL: transcriptURL, audioURL: audioURL)
        } catch {
            try? fileManager.removeItem(at: folder)
            throw error
        }
    }

    /// Removes every export folder, for files left behind if the app quit mid-share.
    public func removeAll() {
        try? FileManager.default.removeItem(at: root)
    }
}
