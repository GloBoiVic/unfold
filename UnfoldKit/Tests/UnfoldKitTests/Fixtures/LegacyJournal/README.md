# LegacyJournal fixture

`LegacyJournal.store` (plus `LegacyJournal_SUPPORT`, which SwiftData names `.LegacyJournal_SUPPORT` next to the store) was written on 2026-12-05 by Unfold's own model code at `main` ac20228: the last version with classification, automatic summaries and stored summary counts. All entries are fictional.

`ClassificationRetirementMigrationTests` opens a copy with the current code. To regenerate it, check out ac20228, add this test to `UnfoldKitTests`, and run
`UNFOLD_WRITE_LEGACY_STORE=/path/LegacyJournal.store swift test --filter writeLegacyStore`.

```swift
import Foundation
import SwiftData
import Testing
@testable import UnfoldKit

// Temporary: writes a journal store with the schema at main ac20228, used as the
// previous-version fixture for the classification retirement migration. Not committed.
@Test(.enabled(if: ProcessInfo.processInfo.environment["UNFOLD_WRITE_LEGACY_STORE"] != nil))
func writeLegacyStore() throws {
    let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["UNFOLD_WRITE_LEGACY_STORE"]!)
    let container = try Persistence.makeContainer(url: url)
    let context = container.mainContext
    func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", n))! }
    func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
    func timed(_ entry: Entry, _ text: String) {
        entry.transcript = text
        entry.wordTimingsData = try! JSONEncoder().encode(evenlyTimed(text).words)
    }
    func label(_ entry: Entry, _ kind: PassageKind, _ quote: String) {
        let range = QuoteLocator(entry.transcript!).locate(quote)!
        entry.passages.append(Passage(kind: kind, quote: quote, range: range))
    }
    func theme(_ entry: Entry, _ name: String, _ quote: String) {
        entry.themes.append(EntryTheme(name: name, quote: quote, range: QuoteLocator(entry.transcript!).locate(quote)!))
    }

    // 1. Fully processed: timings, labels, themes, summary with counts.
    let e1 = Entry(id: id(1), createdAt: date("2026-03-02T08:15:00Z"), audioFileName: "legacy-1.m4a", duration: 74.5, status: .transcribed)
    timed(e1, "Monday on the bus. The paint is lifting all along the port side of Wren. I texted Jo a photo of her. I want to sand the hull before spring.")
    label(e1, .observation, "The paint is lifting all along the port side of Wren")
    label(e1, .reportedAction, "I texted Jo a photo of her")
    label(e1, .intention, "I want to sand the hull before spring")
    theme(e1, "the boat", "The paint is lifting all along the port side of Wren")
    e1.analysisStatus = .analyzed; e1.analysisVersion = 1; e1.analyzedAt = date("2026-03-02T08:20:00Z")
    e1.summary = "I noticed the paint lifting on Wren and sent Jo a photo. I want to sand the hull before spring."
    e1.summaryStatus = .summarized; e1.summaryVersion = FoundationModelsSummarizer().summaryVersion
    var stats = SummaryStats(); stats.words = 30; stats.target = 2; stats.parts = 1; stats.written = 2; stats.kept = 2; stats.seconds = 1.5
    e1.summaryStats = stats

    // 2. Transcribed before word timings; organized; summary failed.
    let e2 = Entry(id: id(2), createdAt: date("2026-03-05T19:40:00Z"), audioFileName: "legacy-2.m4a", duration: 41, status: .transcribed)
    e2.transcript = "Priya rang about the allotment. We decided to plant the beans on Saturday."
    label(e2, .commitment, "We decided to plant the beans on Saturday")
    e2.analysisStatus = .analyzed; e2.analysisVersion = 1; e2.declinedSectionCount = 1
    e2.summaryStatus = .failed; e2.summaryAttempts = 3; e2.summaryFailureReason = "Apple's on-device model declined to summarize this entry. Your transcript is unchanged."

    // 3. Waiting for the model for both steps.
    let e3 = Entry(id: id(3), createdAt: date("2026-03-09T07:05:00Z"), audioFileName: "legacy-3.m4a", duration: 12.25, status: .transcribed)
    timed(e3, "Hal says boats like Wren just want attention.")
    e3.analysisStatus = .waitingForModel; e3.analysisFailureReason = "Turn on Apple Intelligence in Settings so Unfold can organize entries on this iPhone."
    e3.summaryStatus = .waitingForModel; e3.summaryFailureReason = "Turn on Apple Intelligence in Settings so Unfold can summarize entries on this iPhone."

    // 4. Transcription failed.
    let e4 = Entry(id: id(4), createdAt: date("2026-03-10T21:30:00Z"), audioFileName: "legacy-4.m4a", duration: 8, status: .failed)
    e4.transcriptionAttempts = 3; e4.failureReason = "This language isn't supported."

    // 5. Interrupted recording.
    let e5 = Entry(id: id(5), createdAt: date("2026-03-11T06:00:00Z"), audioFileName: "legacy-5.m4a", duration: 0, status: .interrupted)
    e5.failureReason = "The app closed while recording and this audio couldn't be recovered."

    // 6. Re-transcription failed; partial summary kept; organizing failed.
    let e6 = Entry(id: id(6), createdAt: date("2026-03-12T12:45:00Z"), audioFileName: "legacy-6.m4a", duration: 3_725, status: .transcribed)
    e6.transcript = "Long walk with Ines along the canal. We talked about the move for most of it."
    e6.retranscription = .failed; e6.retranscriptionAttempts = 3; e6.retranscriptionFailureReason = "Re-transcribing was interrupted several times."
    e6.analysisStatus = .failed; e6.analysisAttempts = 3; e6.analysisFailureReason = "Organizing was interrupted several times. Tap Retry to try again."
    e6.summary = "I walked along the canal with Ines and we talked about the move."
    e6.summaryStatus = .summarized; e6.summaryIsPartial = true; e6.summaryVersion = 1

    // 7. Saved, not transcribed yet.
    let e7 = Entry(id: id(7), createdAt: date("2026-03-13T22:10:00Z"), audioFileName: "legacy-7.m4a", duration: 5.5, status: .saved)

    // 8. A long note, so its word timings are big enough to be stored outside the database file.
    let e8 = Entry(id: id(8), createdAt: date("2026-03-14T09:00:00Z"), audioFileName: "legacy-8.m4a", duration: 1_800, status: .transcribed)
    timed(e8, Array(repeating: "Sanded the port side of Wren this morning while Jo held the ladder and the radio played.", count: 300).joined(separator: " "))
    e8.summaryStatus = .pending

    for entry in [e1, e2, e3, e4, e5, e6, e7, e8] { context.insert(entry) }
    try context.save()
}
```
