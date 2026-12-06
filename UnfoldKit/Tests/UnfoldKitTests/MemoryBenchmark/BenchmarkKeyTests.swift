import Foundation
import Testing
@testable import UnfoldKit

/// Keeps the answer key true to the journal: every passage points at real
/// text, and the key still covers everything issue #49 asks for. If the
/// journal is edited, these tests name the passages that moved.
@Suite("Memory benchmark answer key")
struct BenchmarkKeyTests {
    @Test("Every entry has a unique ID and a recording date, in recording order")
    func entriesAreWellFormed() throws {
        let (journal, key) = try MemoryBenchmark.load()
        #expect(key.corpusVersion == journal.version)
        #expect(Set(journal.entries.map(\.id)).count == journal.entries.count)
        let dates = journal.entries.map { MemoryBenchmark.recordedDate($0.recordedAt) }
        for (entry, date) in zip(journal.entries, dates) {
            #expect(date != nil, "\(entry.id) has an unreadable recording date \(entry.recordedAt)")
            #expect(!entry.transcript.isEmpty, "\(entry.id) has no transcript")
        }
        let known = dates.compactMap { $0 }
        #expect(known == known.sorted(), "Entries are out of recording order")
    }

    @Test("Every passage's offsets select exactly its quote in that entry")
    func passagesMatchTheJournal() throws {
        let (journal, key) = try MemoryBenchmark.load()
        for question in key.questions {
            for passage in question.evidence {
                guard let entry = journal.entry(passage.entry) else {
                    Issue.record("\(question.id) cites unknown entry \(passage.entry)")
                    continue
                }
                let found = QuoteLocator(entry.transcript).substring(passage.range)
                let actual = entry.transcript.range(of: passage.quote).map { QuoteRange($0, in: entry.transcript) }
                #expect(
                    found == passage.quote,
                    "\(question.id) \(passage.entry): offsets \(passage.location)+\(passage.length) don't select the quote; it is at \(actual.map { "\($0.location)+\($0.length)" } ?? "nowhere")"
                )
            }
        }
    }

    @Test("Questions are well formed: unique IDs, evidence that fits the expectation, real decoys")
    func questionsAreWellFormed() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let ids = Set(journal.entries.map(\.id))
        #expect(Set(key.questions.map(\.id)).count == key.questions.count)
        for question in key.questions {
            switch question.expect {
            case .answer, .noChange:
                #expect(!question.requiredGroups.isEmpty, "\(question.id) expects an answer but has no required evidence")
            case .abstain:
                #expect(question.requiredGroups.isEmpty, "\(question.id) expects abstention but requires evidence")
                #expect(question.covers.contains(.missingAnswer), "\(question.id) abstains without covering missingAnswer")
            }
            if question.expect == .noChange {
                #expect(question.covers.contains(.noChange), "\(question.id) expects no change without covering noChange")
            }
            for decoy in question.decoys {
                #expect(ids.contains(decoy.entry), "\(question.id) names unknown decoy \(decoy.entry)")
                #expect(!question.relevantEntries.contains(decoy.entry), "\(question.id): \(decoy.entry) is both evidence and decoy")
            }
            #expect(!question.answer.isEmpty, "\(question.id) has no reference answer")
        }
    }

    @Test("Event dates are readable and come before the entry was recorded")
    func eventDatesPrecedeRecording() throws {
        let (journal, key) = try MemoryBenchmark.load()
        func check(_ text: String, entry id: String, in context: String) {
            guard let recorded = journal.entry(id).flatMap({ MemoryBenchmark.recordedDate($0.recordedAt) }) else {
                Issue.record("\(context) refers to unknown entry \(id)")
                return
            }
            guard let event = MemoryBenchmark.eventDate(text) else {
                Issue.record("\(context): unreadable event date \(text)")
                return
            }
            #expect(event < recorded, "\(context): event date \(text) isn't before \(id) was recorded")
        }
        for note in key.entries {
            for date in note.eventDates { check(date.date, entry: note.entry, in: "entry note \(note.entry)") }
        }
        for question in key.questions {
            for passage in question.evidence {
                guard let date = passage.eventDate else { continue }
                check(date, entry: passage.entry, in: question.id)
                let noted = key.entries.first { $0.entry == passage.entry }?.eventDates.map(\.date) ?? []
                #expect(noted.contains(date), "\(question.id): \(passage.entry) event date \(date) isn't in the entry notes")
            }
        }
    }

    @Test("The key covers every kind of case issue #49 lists, in every mode")
    func coverageIsComplete() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let covered = Set(key.questions.flatMap(\.covers))
        for feature in BenchmarkKey.Feature.allCases {
            #expect(covered.contains(feature), "No question covers \(feature.rawValue)")
        }
        for mode in BenchmarkKey.Mode.allCases {
            #expect(key.questions.contains { $0.mode == mode }, "No \(mode.rawValue) questions")
        }
        #expect(key.questions.contains { $0.expect == .abstain })
        #expect(key.questions.contains { $0.mode == .trace && $0.expect == .noChange })
        #expect(key.questions.contains { $0.mode == .compare && $0.expect == .noChange })
        #expect(key.questions.contains { $0.covers.contains(.retrospective) && $0.evidence.contains { $0.eventDate != nil } })

        // Enough years and entries that a search has to work for its answer.
        let years = Set(journal.entries.map { $0.recordedAt.prefix(4) })
        #expect(years.count >= 4)
        #expect(journal.entries.count >= 100)
    }
}
