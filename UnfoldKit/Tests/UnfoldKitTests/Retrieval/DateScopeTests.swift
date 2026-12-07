import Foundation
import Testing
@testable import UnfoldKit

/// How well `DateScope` reads periods from questions (issue #50), on a
/// labeled set with a fixed "today" of 6 December 2026. Each case states the
/// period a person most plausibly means and what the parser does today,
/// including its known misses, so a change in behavior shows up here.
/// The printed report is in `docs/research/retrieval.md`.
@Suite("Date scope")
struct DateScopeTests {
    enum Outcome: String, CaseIterable {
        /// The parsed periods are exactly the intended ones.
        case exact
        /// The parsed period contains the intended one but is wider (a day read as its month).
        case wider
        /// A period that isn't the intended one, including a period where none was meant.
        case wrong
        /// A period was meant and none was read.
        case missed
        /// No period was meant and none was read.
        case none
    }

    struct Case {
        let group: String
        let question: String
        let expected: [(String, String)]
        let outcome: Outcome
    }

    static let cases: [Case] = [
        // Absolute
        Case(group: "absolute", question: "What happened in 2023?", expected: [("2023-01-01", "2024-01-01")], outcome: .exact),
        Case(group: "absolute", question: "What was going on at work in spring 2023?", expected: [("2023-03-01", "2023-06-01")], outcome: .exact),
        Case(group: "absolute", question: "Where did I go in the summer of 2024?", expected: [("2024-06-01", "2024-09-01")], outcome: .exact),
        Case(group: "absolute", question: "How was autumn 2022?", expected: [("2022-09-01", "2022-12-01")], outcome: .exact),
        Case(group: "absolute", question: "What did I do in fall 2025?", expected: [("2025-09-01", "2025-12-01")], outcome: .exact),
        Case(group: "absolute", question: "What did I say in August 2022?", expected: [("2022-08-01", "2022-09-01")], outcome: .exact),
        Case(group: "absolute", question: "What about Aug 2024?", expected: [("2024-08-01", "2024-09-01")], outcome: .exact),
        Case(group: "absolute", question: "Anything from Sept 2023?", expected: [("2023-09-01", "2023-10-01")], outcome: .wider),
        Case(group: "absolute", question: "What happened on 3 March 2023?", expected: [("2023-03-03", "2023-03-04")], outcome: .wider),
        Case(group: "absolute", question: "What was I doing in early 2024?", expected: [("2024-01-01", "2024-05-01")], outcome: .exact),
        Case(group: "absolute", question: "Did I feel differently about my job in January 2022 and August 2022?",
             expected: [("2022-01-01", "2022-02-01"), ("2022-08-01", "2022-09-01")], outcome: .exact),
        Case(group: "absolute", question: "Compare how I described Halberd in 2022 with how I described it in 2025.",
             expected: [("2022-01-01", "2023-01-01"), ("2025-01-01", "2026-01-01")], outcome: .exact),
        // Ranges
        Case(group: "range", question: "What happened from 2022 to 2024?", expected: [("2022-01-01", "2025-01-01")], outcome: .exact),
        Case(group: "range", question: "What changed between 2023 and 2025?", expected: [("2023-01-01", "2026-01-01")], outcome: .exact),
        Case(group: "range", question: "What did I write in 2022–2024?", expected: [("2022-01-01", "2025-01-01")], outcome: .exact),
        Case(group: "range", question: "What happened between March and June 2023?", expected: [("2023-03-01", "2023-07-01")], outcome: .exact),
        Case(group: "range", question: "How was work between November 2023 and February 2024?", expected: [("2023-11-01", "2024-03-01")], outcome: .exact),
        Case(group: "range", question: "How was work between November and February 2024?", expected: [("2023-11-01", "2024-03-01")], outcome: .exact),
        Case(group: "range", question: "What have I said about the workshop since 2024?", expected: [("2024-01-01", "now")], outcome: .exact),
        Case(group: "range", question: "What changed since March 2025?", expected: [("2025-03-01", "now")], outcome: .exact),
        Case(group: "range", question: "What did I think of Elsden before 2023?", expected: [("past", "2023-01-01")], outcome: .exact),
        Case(group: "range", question: "What happened after 2024?", expected: [("2025-01-01", "now")], outcome: .exact),
        // Year boundaries
        Case(group: "boundary", question: "How did I feel in winter 2023?", expected: [("2023-12-01", "2024-03-01")], outcome: .exact),
        Case(group: "boundary", question: "What happened in December 2025?", expected: [("2025-12-01", "2026-01-01")], outcome: .exact),
        Case(group: "boundary", question: "What was going on in late 2022?", expected: [("2022-09-01", "2023-01-01")], outcome: .exact),
        Case(group: "boundary", question: "How was last winter?", expected: [("2025-12-01", "2026-03-01")], outcome: .exact),
        Case(group: "boundary", question: "What have I said this winter?", expected: [("2026-12-01", "2027-03-01")], outcome: .exact),
        // Relative to today (Sunday 6 December 2026)
        Case(group: "relative", question: "What have I said this year?", expected: [("2026-01-01", "2027-01-01")], outcome: .exact),
        Case(group: "relative", question: "What happened last year?", expected: [("2025-01-01", "2026-01-01")], outcome: .exact),
        Case(group: "relative", question: "What was I worried about two years ago?", expected: [("2024-01-01", "2025-01-01")], outcome: .exact),
        Case(group: "relative", question: "What was I doing a year ago?", expected: [("2025-01-01", "2026-01-01")], outcome: .exact),
        Case(group: "relative", question: "How did I feel about Elsden last month?", expected: [("2026-11-01", "2026-12-01")], outcome: .exact),
        Case(group: "relative", question: "What have I recorded this month?", expected: [("2026-12-01", "2027-01-01")], outcome: .exact),
        Case(group: "relative", question: "What was I planning last spring?", expected: [("2026-03-01", "2026-06-01")], outcome: .exact),
        Case(group: "relative", question: "Where did I go last summer?", expected: [("2026-06-01", "2026-09-01")], outcome: .exact),
        Case(group: "relative", question: "What did I do this summer?", expected: [("2026-06-01", "2026-09-01")], outcome: .exact),
        Case(group: "relative", question: "What happened last March?", expected: [("2026-03-01", "2026-04-01")], outcome: .exact),
        Case(group: "relative", question: "What was I doing three months ago?", expected: [("2026-09-01", "2026-10-01")], outcome: .exact),
        Case(group: "relative", question: "How has the workshop gone in the past year?", expected: [("2025-12-06T12:00:00", "now")], outcome: .exact),
        Case(group: "relative", question: "What did I record last week?", expected: [("2026-11-29", "2026-12-06")], outcome: .exact),
        // Ambiguous
        Case(group: "ambiguous", question: "What did I do in May?", expected: [("2026-05-01", "2026-06-01")], outcome: .exact),
        Case(group: "ambiguous", question: "What did I do in March?", expected: [("2026-03-01", "2026-04-01")], outcome: .exact),
        Case(group: "ambiguous", question: "What happened in December?", expected: [("2026-12-01", "2027-01-01")], outcome: .exact),
        Case(group: "ambiguous", question: "May I see the entry about the stall?", expected: [], outcome: .none),
        Case(group: "ambiguous", question: "What did I do in the summer?", expected: [("2026-06-01", "2026-09-01")], outcome: .missed),
        Case(group: "ambiguous", question: "What do I usually do in the summer?", expected: [], outcome: .none),
        // Not dates, and what isn't supported
        Case(group: "unsupported", question: "How much did Theo lend me for the car?", expected: [], outcome: .none),
        Case(group: "unsupported", question: "Did I ever pay the 2000 pounds back?", expected: [], outcome: .wrong),
        Case(group: "unsupported", question: "What did I think about the 2020s?", expected: [], outcome: .none),
        Case(group: "unsupported", question: "What happened in twenty twenty-three?", expected: [("2023-01-01", "2024-01-01")], outcome: .missed),
        Case(group: "unsupported", question: "What did I do a couple of years ago?", expected: [("2024-01-01", "2025-01-01")], outcome: .missed),
        Case(group: "unsupported", question: "What happened the year Nan died?", expected: [("2023-01-01", "2024-01-01")], outcome: .missed),
        Case(group: "unsupported", question: "What have I said recently?", expected: [], outcome: .none),
    ]

    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static let now = date("2026-12-06T12:00:00")

    static func date(_ text: String) -> Date {
        switch text {
        case "now": return now
        case "past": return .distantPast
        default:
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = text.count > 10 ? "yyyy-MM-dd'T'HH:mm:ss" : "yyyy-MM-dd"
            return formatter.date(from: text)!
        }
    }

    static func outcome(of item: Case) -> (Outcome, [DateScope.Period]) {
        let parsed = DateScope.periods(in: item.question, now: now, calendar: utc)
        let expected = item.expected.map { DateInterval(start: date($0.0), end: date($0.1)) }
        let got = parsed.map(\.interval)
        let outcome: Outcome = switch (expected.isEmpty, got.isEmpty) {
        case (true, true): .none
        case (false, true): .missed
        case (true, false): .wrong
        case (false, false):
            if got == expected { .exact }
            else if got.count == expected.count, zip(got, expected).allSatisfy({ $0.start <= $1.start && $0.end >= $1.end }) { .wider }
            else { .wrong }
        }
        return (outcome, parsed)
    }

    @Test("Every labeled question parses as recorded, misses included")
    func labeledSet() {
        var counts: [Outcome: Int] = [:]
        var lines: [String] = []
        for item in Self.cases {
            let (outcome, parsed) = Self.outcome(of: item)
            counts[outcome, default: 0] += 1
            #expect(outcome == item.outcome, "\(item.question): \(outcome.rawValue), recorded as \(item.outcome.rawValue); read \(parsed.map(\.phrase))")
            lines.append("| \(item.group) | \(item.question) | \(parsed.map { "\($0.phrase) (\($0.kind.rawValue))" }.joined(separator: "; ")) | \(outcome.rawValue) |")
        }
        let parsedCases = (counts[.exact] ?? 0) + (counts[.wider] ?? 0) + (counts[.wrong] ?? 0)
        let meant = (counts[.exact] ?? 0) + (counts[.wider] ?? 0) + (counts[.missed] ?? 0) + Self.cases.filter { $0.outcome == .wrong && !$0.expected.isEmpty }.count
        let f = { (n: Int, d: Int) in String(format: "%.2f", d == 0 ? 0 : Double(n) / Double(d)) }
        print("""
        Date scope on \(Self.cases.count) labeled questions: \(Outcome.allCases.map { "\($0.rawValue) \(counts[$0] ?? 0)" }.joined(separator: ", ")).
        Precision (exact, of questions where a period was read): \(f(counts[.exact] ?? 0, parsedCases)); containing the intended period: \(f((counts[.exact] ?? 0) + (counts[.wider] ?? 0), parsedCases)).
        Recall (intended period found or contained, of questions meaning one): \(f((counts[.exact] ?? 0) + (counts[.wider] ?? 0), meant)).

        | Kind | Question | Read as | Outcome |
        | --- | --- | --- | --- |
        \(lines.joined(separator: "\n"))
        """)
    }

    @Test("A named period moves its entries up, labels them, and hides nothing")
    func periodsBoostAndShow() throws {
        let (journal, _) = try MemoryBenchmark.load()
        let index = try RetrievalIndex(url: nil, embedder: nil)
        try index.sync(journal.entries.map {
            IndexableEntry(id: $0.id, recordedAt: MemoryBenchmark.recordedDate($0.recordedAt)!, transcript: $0.transcript, timings: [])
        })
        let question = "What was going on at work in spring 2023?"
        let withDates = try index.search(question, limit: 200, now: Self.now, calendar: Self.utc)
        let without = try index.search(question, options: SearchOptions(dates: false), limit: 200, now: Self.now, calendar: Self.utc)
        // The period is shown to the person, and entries from it are marked.
        #expect(try index.namedPeriods(in: question, now: Self.now, calendar: Self.utc).map(\.phrase) == ["spring 2023"])
        #expect(withDates.first?.inNamedPeriod == true)
        let matched = Set(without.map(\.entry))
        let flags = withDates.filter { matched.contains($0.entry) }.map(\.inNamedPeriod)
        #expect(flags == flags.sorted { $0 && !$1 }, "A match from the period ranks below one from outside it")
        // Every entry found without dates is still there with them.
        #expect(Set(without.map(\.entry)).isSubset(of: Set(withDates.map(\.entry))))
        #expect(withDates.contains { !$0.inNamedPeriod })

        // A period with no recordings changes nothing and isn't shown as applied.
        let event = "What happened to my wrist in summer 2019?"
        #expect(try index.namedPeriods(in: event, now: Self.now, calendar: Self.utc).isEmpty)
        let eventWithDates = try index.search(event, now: Self.now, calendar: Self.utc).map(\.entry)
        let eventWithout = try index.search(event, options: SearchOptions(dates: false), now: Self.now, calendar: Self.utc).map(\.entry)
        #expect(eventWithDates == eventWithout)
    }

    @Test("Ten matches from the named period can push a match from outside it below the first page, but never out of the ranking")
    func outsideMatchCanLeaveTheFirstPage() throws {
        let index = try RetrievalIndex(url: nil, embedder: nil)
        // Eleven March 2023 entries mention the kayak; the one that answers the question is from 2024.
        var entries = (1...11).map { day in
            IndexableEntry(id: "march-\(day)", recordedAt: Self.date(String(format: "2023-03-%02dT09:00:00", day)), transcript: "Took the kayak out on the reservoir again.", timings: [])
        }
        entries.append(IndexableEntry(id: "answer", recordedAt: Self.date("2024-05-02T09:00:00"), transcript: "Selling the kayak to a neighbour today.", timings: []))
        try index.sync(entries)
        let question = "When did I sell the kayak in March 2023?"

        // Default page of 10: the eleven in-period matches fill it.
        let page = try index.search(question, now: Self.now, calendar: Self.utc)
        #expect(page.count == 10 && page.allSatisfy(\.inNamedPeriod))
        #expect(!page.contains { $0.entry == "answer" })
        // It's still ranked, right after them, and dates off puts it first.
        let all = try index.search(question, limit: 50, now: Self.now, calendar: Self.utc)
        #expect(all.firstIndex { $0.entry == "answer" } == 11)
        #expect(try index.search(question, options: SearchOptions(dates: false), now: Self.now, calendar: Self.utc).first?.entry == "answer")
    }
}
