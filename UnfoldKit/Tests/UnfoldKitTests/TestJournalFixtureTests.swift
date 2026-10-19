import Foundation
import Testing

// The fictional test journal is the answer key for extraction (M2) and linking (M3).
// These tests only check that the answer key is consistent with itself.

struct TestJournalFile: Decodable, Sendable {
    struct Passage: Decodable, Sendable {
        let quote: String
        let kind: String
        let subject: String
    }

    struct Entry: Decodable, Sendable {
        let id: String
        let recordedAt: String
        let transcript: String
        let passages: [Passage]
        let themes: [String]
    }

    struct Ref: Decodable, Sendable, Hashable {
        let entry: String
        let quote: String
    }

    struct Link: Decodable, Sendable {
        let intention: Ref
        let action: Ref
        let note: String
    }

    struct Unconfirmed: Decodable, Sendable {
        let entry: String
        let quote: String
        let note: String
    }

    let version: Int
    let entries: [Entry]
    let links: [Link]
    let unconfirmed: [Unconfirmed]
    let nonLinks: [Link]

    static func load() throws -> TestJournalFile {
        let url = try #require(Bundle.module.url(forResource: "TestJournal", withExtension: "json"))
        return try JSONDecoder().decode(TestJournalFile.self, from: Data(contentsOf: url))
    }

    func entry(_ id: String) -> Entry? { entries.first { $0.id == id } }

    func passage(_ ref: Ref) -> Passage? {
        entry(ref.entry)?.passages.first { $0.quote == ref.quote }
    }

    func recordedAt(_ id: String) -> Date? {
        entry(id).flatMap { TestJournalFile.parse($0.recordedAt) }
    }

    static func parse(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: text)
    }
}

@Suite("Fictional test journal")
struct TestJournalFixtureTests {
    static let validKinds: Set<String> = ["observation", "intention", "commitment", "reportedAction"]
    static let intentionKinds: Set<String> = ["intention", "commitment"]

    // Themes that are single-entry on purpose.
    static let singleEntryThemes: Set<String> = ["guitar"]

    let journal: TestJournalFile

    init() throws {
        journal = try TestJournalFile.load()
    }

    @Test("Entry ids are unique and recorded times are valid and increasing")
    func idsAndTimes() {
        let ids = journal.entries.map(\.id)
        #expect(Set(ids).count == ids.count)
        let dates = journal.entries.map { TestJournalFile.parse($0.recordedAt) }
        #expect(dates.allSatisfy { $0 != nil })
        let times = dates.compactMap { $0 }
        #expect(zip(times, times.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test("Every quote is an exact substring of its transcript, found once")
    func quotesAreExact() {
        for entry in journal.entries {
            for passage in entry.passages {
                let occurrences = entry.transcript.components(separatedBy: passage.quote).count - 1
                #expect(occurrences == 1, "\(entry.id): quote must appear exactly once: \(passage.quote)")
            }
        }
    }

    @Test("Labeled passages in one entry do not overlap")
    func passagesDoNotOverlap() {
        for entry in journal.entries {
            let ranges = entry.passages.compactMap { entry.transcript.range(of: $0.quote) }
            for (i, a) in ranges.enumerated() {
                for b in ranges[(i + 1)...] {
                    #expect(!a.overlaps(b), "\(entry.id): overlapping passages")
                }
            }
        }
    }

    @Test("Every passage has a valid kind and a subject")
    func kindsAreValid() {
        for entry in journal.entries {
            for passage in entry.passages {
                #expect(Self.validKinds.contains(passage.kind), "\(entry.id): bad kind \(passage.kind)")
                #expect(!passage.subject.isEmpty)
            }
        }
    }

    @Test("Each link goes from an intention or commitment to a later reported action")
    func linksAreWellFormed() throws {
        #expect(!journal.links.isEmpty)
        for link in journal.links {
            let intention = try #require(journal.passage(link.intention), "missing \(link.intention.quote)")
            let action = try #require(journal.passage(link.action), "missing \(link.action.quote)")
            #expect(Self.intentionKinds.contains(intention.kind))
            #expect(action.kind == "reportedAction")
            let said = try #require(journal.recordedAt(link.intention.entry))
            let done = try #require(journal.recordedAt(link.action.entry))
            #expect(done > said, "action must be recorded after the intention: \(link.intention.quote)")
            #expect(!link.note.isEmpty)
        }
    }

    @Test("Every intention or commitment is either linked or unconfirmed, never both, never neither")
    func intentionsAccountedFor() throws {
        var seen: [TestJournalFile.Ref: Int] = [:]
        for link in journal.links { seen[link.intention, default: 0] += 1 }
        for item in journal.unconfirmed {
            let ref = TestJournalFile.Ref(entry: item.entry, quote: item.quote)
            let passage = try #require(journal.passage(ref), "missing \(item.quote)")
            #expect(Self.intentionKinds.contains(passage.kind))
            #expect(!item.note.isEmpty)
            seen[ref, default: 0] += 1
        }

        var expected: Set<TestJournalFile.Ref> = []
        for entry in journal.entries {
            for passage in entry.passages where Self.intentionKinds.contains(passage.kind) {
                expected.insert(TestJournalFile.Ref(entry: entry.id, quote: passage.quote))
            }
        }
        #expect(Set(seen.keys) == expected)
        #expect(seen.values.allSatisfy { $0 == 1 })
    }

    @Test("Decoy pairs point at real passages and are not also real links")
    func nonLinksAreDecoys() throws {
        #expect(!journal.nonLinks.isEmpty)
        let realPairs = Set(journal.links.map { [$0.intention, $0.action] })
        for decoy in journal.nonLinks {
            let intention = try #require(journal.passage(decoy.intention), "missing \(decoy.intention.quote)")
            let action = try #require(journal.passage(decoy.action), "missing \(decoy.action.quote)")
            #expect(Self.intentionKinds.contains(intention.kind))
            #expect(action.kind == "reportedAction")
            #expect(!realPairs.contains([decoy.intention, decoy.action]))
            #expect(!decoy.note.isEmpty)
        }
    }

    @Test("Every theme appears in at least two entries unless it is single-entry by design")
    func themesRecur() {
        var counts: [String: Int] = [:]
        for entry in journal.entries {
            for theme in Set(entry.themes) { counts[theme, default: 0] += 1 }
        }
        for (theme, count) in counts where !Self.singleEntryThemes.contains(theme) {
            #expect(count >= 2, "theme \(theme) appears only once")
        }
        for theme in Self.singleEntryThemes {
            #expect(counts[theme] == 1, "\(theme) is on the single-entry list but is not single-entry")
        }
    }

    @Test("The journal has the intended size and mix of entry lengths")
    func shape() {
        #expect(journal.version == 1)
        #expect((38...45).contains(journal.entries.count))
        let words = journal.entries.map { $0.transcript.split(whereSeparator: \.isWhitespace).count }
        let long = words.filter { $0 >= 900 }
        #expect((3...4).contains(long.count))
        #expect(long.allSatisfy { $0 <= 1500 })
        let regular = words.filter { $0 < 900 }
        #expect(regular.allSatisfy { (80...300).contains($0) })

        let days = Dictionary(grouping: journal.entries) { String($0.recordedAt.prefix(10)) }
        #expect(days.values.contains { $0.count >= 3 })
        #expect(days.values.filter { $0.count >= 2 }.count >= 4)
    }
}
