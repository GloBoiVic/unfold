import Foundation
import SQLite3
import SwiftData
import Testing
@testable import UnfoldKit

/// `Fixtures/LegacyJournal` is a real store written by Unfold's own model code
/// at main ac20228, the last version with classification and automatic
/// summaries, with fictional entries in every state. Its long entry keeps its
/// word timings in a separate file (`LegacyJournal_SUPPORT`), like long
/// recordings do on the iPhone. Each test opens a copy; the fixture is never changed.
@Suite("Migrating journals from before classification was retired")
struct ClassificationRetirementMigrationTests {
    static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", n))! }
    static func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    static let longTranscript = Array(
        repeating: "Sanded the port side of Wren this morning while Jo held the ladder and the radio played.", count: 300
    ).joined(separator: " ")

    /// A copy of the fixture in a temporary folder, laid out the way SwiftData expects.
    static func copyOfLegacyStore() throws -> URL {
        let source = try #require(Bundle.module.url(forResource: "LegacyJournal", withExtension: nil))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("UnfoldTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = folder.appendingPathComponent("Journal.store")
        try FileManager.default.copyItem(at: source.appendingPathComponent("LegacyJournal.store"), to: store)
        try FileManager.default.copyItem(
            at: source.appendingPathComponent("LegacyJournal_SUPPORT"),
            to: folder.appendingPathComponent(".Journal_SUPPORT")
        )
        return store
    }

    func entries(in container: ModelContainer) throws -> [UUID: Entry] {
        let all = try container.mainContext.fetch(FetchDescriptor<Entry>())
        return Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    }

    @Test("Every recording, transcript, timestamp, word timing and summary survives the upgrade")
    func everythingKept() throws {
        let url = try Self.copyOfLegacyStore()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let container = try Persistence.makeContainer(url: url)
        let entries = try entries(in: container)
        #expect(entries.count == 8)

        let e1 = try #require(entries[Self.id(1)])
        let text1 = "Monday on the bus. The paint is lifting all along the port side of Wren. I texted Jo a photo of her. I want to sand the hull before spring."
        #expect(e1.createdAt == Self.date("2026-03-02T08:15:00Z"))
        #expect(e1.duration == 74.5)
        #expect(e1.audioFileName == "legacy-1.m4a")
        #expect(e1.status == .transcribed)
        #expect(e1.transcript == text1)
        #expect(e1.wordTimeline.words == evenlyTimed(text1).words)
        #expect(e1.summary == "I noticed the paint lifting on Wren and sent Jo a photo. I want to sand the hull before spring.")
        #expect(e1.summaryStatus == .summarized)
        #expect(!e1.summaryIsPartial)

        let e2 = try #require(entries[Self.id(2)])
        #expect(e2.transcript == "Priya rang about the allotment. We decided to plant the beans on Saturday.")
        #expect(!e2.hasWordTimings)
        #expect(e2.summary == nil)
        #expect(e2.summaryStatus == .failed)

        let e3 = try #require(entries[Self.id(3)])
        #expect(e3.duration == 12.25)
        #expect(e3.wordTimeline.words == evenlyTimed("Hal says boats like Wren just want attention.").words)

        let e4 = try #require(entries[Self.id(4)])
        #expect(e4.status == .failed)
        #expect(e4.transcriptionAttempts == 3)
        #expect(e4.failureReason == "This language isn't supported.")

        let e5 = try #require(entries[Self.id(5)])
        #expect(e5.status == .interrupted)
        #expect(e5.failureReason == "The app closed while recording and this audio couldn't be recovered.")

        let e6 = try #require(entries[Self.id(6)])
        #expect(e6.duration == 3_725)
        #expect(e6.transcript == "Long walk with Ines along the canal. We talked about the move for most of it.")
        #expect(e6.retranscription == .failed)
        #expect(e6.retranscriptionFailureReason == "Re-transcribing was interrupted several times.")
        #expect(e6.summary == "I walked along the canal with Ines and we talked about the move.")
        #expect(e6.summaryIsPartial)

        let e7 = try #require(entries[Self.id(7)])
        #expect(e7.status == .saved)
        #expect(e7.createdAt == Self.date("2026-03-13T22:10:00Z"))

        let e8 = try #require(entries[Self.id(8)])
        #expect(e8.transcript == Self.longTranscript)
        #expect(e8.wordTimeline.words == evenlyTimed(Self.longTranscript).words)
        #expect(e8.wordTimeline.words.count == 300 * 17)

        // None were asked for under the new rule, including the ones with a summary.
        #expect(entries.values.allSatisfy { !$0.summaryRequested })
    }

    @Test("After the upgrade, the first launch summarizes nothing and keeps every summary")
    func firstLaunchSummarizesNothing() async throws {
        let url = try Self.copyOfLegacyStore()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let container = try Persistence.makeContainer(url: url)
        let summarizer = FakeSummarizer()
        let (journal, _) = try makeJournal(summarizer: summarizer, container: container)

        try journal.recoverInterruptedWork()
        await journal.processPending()

        let entries = try entries(in: container)
        #expect(summarizer.requests.isEmpty)
        #expect(!journal.hasEntriesWaitingForModel)
        #expect(entries[Self.id(1)]?.summary == "I noticed the paint lifting on Wren and sent Jo a photo. I want to sand the hull before spring.")
        #expect(entries[Self.id(6)]?.summary == "I walked along the canal with Ines and we talked about the move.")
        #expect(entries[Self.id(3)]?.summary == nil)
        // The saved entry is still transcribed, as before.
        #expect(entries[Self.id(7)]?.status == .transcribed)
    }

    @Test("The classification and diagnostics columns are gone from the upgraded store")
    func retiredColumnsRemoved() throws {
        let url = try Self.copyOfLegacyStore()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let before = try Self.columns(of: url)
        #expect(before.isSuperset(of: Self.retired))

        do { _ = try entries(in: Persistence.makeContainer(url: url)) }

        let after = try Self.columns(of: url)
        #expect(after.isDisjoint(with: Self.retired))
        #expect(after.isSuperset(of: ["ZTRANSCRIPT", "ZWORDTIMINGSDATA", "ZSUMMARY", "ZCREATEDAT", "ZAUDIOFILENAME", "ZSUMMARYREQUESTED"]))
    }

    /// Organizing results, the summary counts shown in Settings, and the summary version.
    static let retired: Set<String> = [
        "ZANALYSISSTATUSRAW", "ZANALYSISATTEMPTS", "ZANALYSISFAILUREREASON", "ZANALYSISVERSION", "ZANALYZEDAT",
        "ZPASSAGES", "ZTHEMES", "ZDECLINEDSECTIONCOUNT",
        "ZWORDS", "ZTARGET", "ZPARTS", "ZDECLINEDPARTS", "ZWRITTEN", "ZKEPT",
        "ZDROPPEDFORNAMES", "ZDROPPEDFORWORDING", "ZCUTFORLENGTH", "ZCOMBINED", "ZSECONDS",
        "ZSUMMARYVERSION",
    ]

    static func columns(of url: URL) throws -> Set<String> {
        var database: OpaquePointer?
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            throw TestFailure()
        }
        defer { sqlite3_close(database) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "PRAGMA table_info(ZENTRY)", -1, &statement, nil) == SQLITE_OK else {
            throw TestFailure()
        }
        defer { sqlite3_finalize(statement) }
        var names: Set<String> = []
        while sqlite3_step(statement) == SQLITE_ROW {
            names.insert(String(cString: sqlite3_column_text(statement, 1)))
        }
        return names
    }
}
