import Foundation
import Testing
@testable import UnfoldKit

@Suite("Sharing an entry")
struct EntryExportTests {
    // Fixed so the expected text doesn't depend on the Mac running the tests.
    private let utc = TimeZone(identifier: "UTC")!
    private let english = Locale(identifier: "en_US")
    /// Saturday, October 24, 2026, 14:32:07 UTC.
    private let recordedAt = Date(timeIntervalSince1970: 1_792_852_327)

    private func markdown(
        status: EntryStatus = .transcribed,
        transcript: String? = "Fictional note about the garden bench.",
        failureReason: String? = nil,
        duration: TimeInterval = 192
    ) -> String {
        EntryExport.markdown(
            createdAt: recordedAt, duration: duration, status: status, transcript: transcript,
            failureReason: failureReason, locale: english, timeZone: utc
        )
    }

    // MARK: Format

    @Test("The file has the date, time, length and the transcript")
    func format() {
        #expect(markdown() == """
            # Unfold voice note

            - Date: Saturday, October 24, 2026
            - Time: 2:32\u{202F}PM
            - Length: 3 min 12 sec

            ## Transcript

            Fictional note about the garden bench.

            """)
    }

    @Test("The transcript is shared exactly as written, line breaks and all")
    func transcriptUnchanged() {
        let raw = "  First line, um, with odd   spacing.\n\n## Not a heading\n- not a list\nLast line.  "
        #expect(markdown(transcript: raw).hasSuffix("## Transcript\n\n" + raw + "\n"))
    }

    @Test("The summary and organizing never go in the file")
    func onlyYourWords() {
        let text = markdown()
        #expect(!text.localizedCaseInsensitiveContains("summary"))
        #expect(!text.localizedCaseInsensitiveContains("on-device AI"))
    }

    @Test("Length reads naturally from seconds to hours")
    func lengthText() {
        #expect(EntryExport.lengthText(0) == "0 sec")
        #expect(EntryExport.lengthText(42.9) == "42 sec")
        #expect(EntryExport.lengthText(60) == "1 min")
        #expect(EntryExport.lengthText(192) == "3 min 12 sec")
        #expect(EntryExport.lengthText(3730) == "1 hr 2 min 10 sec")
    }

    // MARK: Entries without a transcript

    @Test("An entry still waiting to be transcribed says so instead of leaving a blank")
    func notTranscribedYet() {
        for status in [EntryStatus.saved, .transcribing, .recording] {
            let text = markdown(status: status, transcript: nil)
            #expect(text.hasSuffix("## Transcript\n\nThis recording has not been transcribed yet.\n"))
        }
    }

    @Test("A failed entry says why it has no transcript")
    func failedEntry() {
        let text = markdown(status: .failed, transcript: nil, failureReason: "The language isn't supported.")
        #expect(text.hasSuffix("Unfold couldn't transcribe this recording. The language isn't supported.\n"))
        #expect(text.contains("- Length: 3 min 12 sec"))
    }

    @Test("A failed entry without a reason still reads cleanly")
    func failedWithoutReason() {
        let text = markdown(status: .failed, transcript: nil)
        #expect(text.hasSuffix("Unfold couldn't transcribe this recording.\n"))
    }

    @Test("A recording with no words says so")
    func emptyTranscript() {
        #expect(markdown(transcript: " \n ").hasSuffix("No words were found in this recording.\n"))
    }

    @Test("An interrupted recording says it could not be recovered")
    func interrupted() {
        #expect(markdown(status: .interrupted, transcript: nil).contains("could not be recovered"))
    }

    // MARK: File names

    @Test("File names come from the recording time, with no journal text")
    func fileName() {
        #expect(EntryExport.baseFileName(createdAt: recordedAt, timeZone: utc) == "Unfold 2026-10-24 14-32-07")
    }

    @Test("File names use the person's time zone")
    func fileNameTimeZone() {
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        #expect(EntryExport.baseFileName(createdAt: recordedAt, timeZone: tokyo) == "Unfold 2026-10-24 23-32-07")
    }

    // MARK: Temporary files

    private func makeEntry(in journal: Journal, transcript: String?, status: EntryStatus) throws -> Entry {
        let entry = try journal.beginEntry(at: recordedAt)
        try writeAudio(seconds: 1, to: journal.audio.url(for: entry.audioFileName))
        entry.duration = 1
        entry.transcript = transcript
        entry.status = status
        return entry
    }

    private func makeExporter() -> EntryExporter {
        EntryExporter(root: FileManager.default.temporaryDirectory
            .appendingPathComponent("UnfoldExportTests-\(UUID().uuidString)", isDirectory: true))
    }

    @Test("Sharing the transcript alone writes one Markdown file")
    func transcriptOnly() throws {
        let (journal, _) = try makeJournal()
        let exporter = makeExporter()
        defer { exporter.removeAll() }
        let entry = try makeEntry(in: journal, transcript: "Fictional words.", status: .transcribed)

        let export = try exporter.prepare(entry, audio: journal.audio, includeAudio: false, locale: english, timeZone: utc)

        #expect(export.files.map(\.lastPathComponent) == ["Unfold 2026-10-24 14-32-07.md"])
        #expect(try String(contentsOf: export.transcriptURL, encoding: .utf8).contains("Fictional words."))
    }

    @Test("Sharing with audio adds a copy that opens, and leaves the recording alone")
    func withAudio() throws {
        let (journal, _) = try makeJournal()
        let exporter = makeExporter()
        defer { exporter.removeAll() }
        let entry = try makeEntry(in: journal, transcript: "Fictional words.", status: .transcribed)

        let export = try exporter.prepare(entry, audio: journal.audio, includeAudio: true, locale: english, timeZone: utc)

        #expect(export.files.map(\.lastPathComponent) == ["Unfold 2026-10-24 14-32-07.md", "Unfold 2026-10-24 14-32-07.m4a"])
        let copy = try #require(export.audioURL)
        #expect(copy != journal.audio.url(for: entry.audioFileName))
        #expect(try Data(contentsOf: copy) == Data(contentsOf: journal.audio.url(for: entry.audioFileName)))
        #expect(journal.audio.fileExists(entry.audioFileName))
    }

    @Test("A failed entry can still share its recording")
    func failedEntryWithAudio() throws {
        let (journal, _) = try makeJournal()
        let exporter = makeExporter()
        defer { exporter.removeAll() }
        let entry = try makeEntry(in: journal, transcript: nil, status: .failed)
        entry.failureReason = "The language isn't supported."

        let export = try exporter.prepare(entry, audio: journal.audio, includeAudio: true, locale: english, timeZone: utc)

        #expect(export.audioURL != nil)
        #expect(try String(contentsOf: export.transcriptURL, encoding: .utf8).contains("couldn't transcribe"))
    }

    @Test("A recording that is gone is left out instead of failing the share")
    func missingAudio() throws {
        let (journal, _) = try makeJournal()
        let exporter = makeExporter()
        defer { exporter.removeAll() }
        let entry = try makeEntry(in: journal, transcript: "Fictional words.", status: .transcribed)
        journal.audio.delete(entry.audioFileName)

        let export = try exporter.prepare(entry, audio: journal.audio, includeAudio: true)

        #expect(export.audioURL == nil)
        #expect(export.files.count == 1)
    }

    @Test("Cleaning up removes the files, and two shares never mix")
    func cleanUp() throws {
        let (journal, _) = try makeJournal()
        let exporter = makeExporter()
        defer { exporter.removeAll() }
        let entry = try makeEntry(in: journal, transcript: "Fictional words.", status: .transcribed)

        let first = try exporter.prepare(entry, audio: journal.audio, includeAudio: true)
        let second = try exporter.prepare(entry, audio: journal.audio, includeAudio: true)
        #expect(first.folder != second.folder)

        first.cleanUp()
        #expect(!FileManager.default.fileExists(atPath: first.folder.path))
        #expect(FileManager.default.fileExists(atPath: second.transcriptURL.path))

        exporter.removeAll()
        #expect(!FileManager.default.fileExists(atPath: exporter.root.path))
    }

    @Test("Export files stay out of the Recordings folder and out of backups")
    func staysOutOfRecordingsAndBackups() throws {
        let (journal, _) = try makeJournal()
        let exporter = makeExporter()
        defer { exporter.removeAll() }
        let entry = try makeEntry(in: journal, transcript: "Fictional words.", status: .transcribed)
        let before = try FileManager.default.contentsOfDirectory(atPath: journal.audio.directory.path)

        let export = try exporter.prepare(entry, audio: journal.audio, includeAudio: true)

        #expect(try FileManager.default.contentsOfDirectory(atPath: journal.audio.directory.path) == before)
        #expect(!export.folder.path.hasPrefix(journal.audio.directory.path))
        #expect(try exporter.root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)

        // The real default is the system temporary folder, not app storage.
        let appStorage = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false
        )
        #expect(!EntryExporter.defaultRoot.path.hasPrefix(appStorage.path))
        #expect(EntryExporter.defaultRoot.path.hasPrefix(FileManager.default.temporaryDirectory.path))
    }
}
