import AVFoundation
import Foundation

/// Owns the folder where recordings live. Audio never leaves this folder.
public struct AudioStore: Sendable {
    public let directory: URL

    public init(directory: URL) throws {
        self.directory = directory
        var attributes: [FileAttributeKey: Any] = [:]
        #if os(iOS)
        // Readable after the first unlock, so a recording can keep writing
        // while the screen is locked.
        attributes[.protectionKey] = FileProtectionType.completeUntilFirstUserAuthentication
        #endif
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: attributes
        )
    }

    /// Application Support/Recordings, the app's private storage.
    public static func appDefault() throws -> AudioStore {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        return try AudioStore(directory: base.appendingPathComponent("Recordings", isDirectory: true))
    }

    public func newFileName() -> String {
        UUID().uuidString + ".m4a"
    }

    public func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }

    public func fileExists(_ fileName: String) -> Bool {
        FileManager.default.fileExists(atPath: url(for: fileName).path)
    }

    public func delete(_ fileName: String) {
        try? FileManager.default.removeItem(at: url(for: fileName))
    }

    /// Length of a recording in seconds, or nil if the file can't be read
    /// (for example, a recording cut off by a crash).
    public func playableDuration(of fileName: String) -> TimeInterval? {
        guard let file = try? AVAudioFile(forReading: url(for: fileName)) else { return nil }
        let rate = file.processingFormat.sampleRate
        guard rate > 0, file.length > 0 else { return nil }
        return Double(file.length) / rate
    }

    /// Deletes audio files no entry refers to.
    public func removeOrphans(keeping fileNames: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in files where !fileNames.contains(name) {
            delete(name)
        }
    }

    /// Whether iOS includes this folder in iPhone backups (iCloud or computer).
    public var isIncludedInBackups: Bool {
        let values = try? directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        return !(values?.isExcludedFromBackup ?? false)
    }
}
