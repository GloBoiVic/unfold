import Foundation
@testable import UnfoldKit

// Research prototype for issue #51. Not used by the app.

/// Where a thread starts: a question typed into search, or a passage the
/// person is looking at ("follow this thought").
enum ThreadSeed: Hashable, Sendable {
    case question(String)
    /// A passage as #58 cites it: a range and fingerprints of the quote, transcript and timings. No words.
    case passage(Citation)
}

/// Why a stop is in a thread. Every link says what kind it is, which
/// passages it starts from (with their dates) and whether Unfold inferred it
/// or the person made it. Links are computed for one thread and thrown away.
struct ThreadLink: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        /// The thread's own question or starting passage matches it (keywords
        /// and on-device word meaning). Sources are empty: it starts from the seed.
        case matchesSeed
        /// Shares these uncommon words with a source passage.
        case sharedWords([String])
        /// Mentions this name, which the source passages mention.
        case sharedName(String)
        /// Close in meaning to a source passage (contextual embedding, passage to passage).
        case similarMeaning
        /// Recorded in a period a source passage talks about ("in February 2023").
        case samePeriod(DateInterval)
        /// The person linked the two passages themselves.
        case userMade
    }

    enum Origin: Hashable, Sendable {
        case inferred
        /// When the person made the link.
        case userMade(Date)
    }

    struct Source: Hashable, Sendable {
        let passage: String
        let recordedAt: Date
    }

    let kind: Kind
    let origin: Origin
    let sources: [Source]
    /// Strength where there is one (a late-interaction score); nil otherwise.
    let score: Double?

    var isUserMade: Bool { if case .userMade = origin { true } else { false } }
}

/// A link the person made between two passages. A design option only: the
/// prototype never stores one. Both ends are kept as #58 keeps citations, so
/// a re-transcription can't make the link point at different words.
struct UserLink: Hashable, Sendable {
    let from: Citation
    let to: Citation
    let createdAt: Date
}

/// One moment in a thread: the person's own words, where they are in the
/// transcript and audio, when they were said, and why they are here.
struct ThreadStop: Sendable {
    let passage: IndexedPassage
    let recordedAt: Date
    /// Earlier periods the quote itself names ("back in summer 2019").
    let eventDates: [DateInterval]
    /// Where the passage is in the recording, from the word timings current
    /// when the thread was built. The stop holds no words: whatever shows it
    /// asks `ThreadQuotes.resolve` (#58's resolver) at that moment.
    let audioStart: TimeInterval?
    let audioEnd: TimeInterval?
    let links: [ThreadLink]
    /// Relevance to the seed; only used to choose stops, never shown.
    let score: Double

    var entry: String { passage.entry }
    var isInferred: Bool { links.contains { !$0.isUserMade } }
}

/// A short, temporary, chronological list of passages about one thought.
/// It makes no claim about how the person changed; it only shows their words in order.
struct ThoughtThread: Sendable {
    enum Note: Equatable, Sendable {
        /// Nothing in the journal matched.
        case nothingFound
        /// Every stop falls in one period, so the thread can't show a development.
        case singlePeriod
        /// A passage (by ID) no longer matches its transcript or timings, or its entry is gone, so it was left out.
        case dropped(String, Resolution)
    }

    let seed: ThreadSeed
    /// In recording order, oldest first.
    let stops: [ThreadStop]
    /// The same entries in the order they were chosen (most relevant first), for scoring.
    let ranked: [String]
    let notes: [Note]
}

// MARK: Event dates

/// Earlier periods a passage names explicitly, read without a model:
/// "in January 2018", "back in summer 2019", "since February 2023". Only a
/// period that ends before the recording counts, and only after "in" or
/// "since", so "list every entry from 2023" isn't an event. Relative dates
/// ("two years ago", "the Thursday before") aren't read.
enum EventDates {
    static func read(in text: String, recordedAt: Date, calendar: Calendar) -> [DateInterval] {
        let pattern = /(?i)\b(?:in|since)\s+((?:(?:january|february|march|april|may|june|july|august|september|october|november|december|spring|summer|autumn|fall|winter)\s+(?:of\s+)?)?(?:19|20)\d\d)\b/
        var found: [DateInterval] = []
        for match in text.matches(of: pattern) {
            for period in DateScope.periods(in: String(match.output.1), now: recordedAt, calendar: calendar).map(\.interval)
            where period.end <= recordedAt && !found.contains(period) {
                found.append(period)
            }
        }
        return found
    }
}

// MARK: Quotes

/// Every word a thread shows goes through #58's `PassageResolver`, which
/// checks it against the entry as it is now: a passage whose transcript or
/// timings changed since it was indexed or cited, or whose entry is gone, is
/// refused, so a thread can't show words or audio times that are no longer there.
struct ThreadQuotes {
    let entries: [String: IndexableEntry]

    init(entries: [IndexableEntry]) {
        self.entries = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    func resolve(_ passage: IndexedPassage) -> Resolution {
        PassageResolver.resolve(passage, in: entries[passage.entry])
    }

    /// A cited passage (a seed or the end of a person's link) as an index
    /// passage, or why it can't be shown.
    func passage(for citation: Citation) -> Result<IndexedPassage, ThreadQuoteError> {
        let resolution = PassageResolver.resolve(citation, in: entries[citation.entry])
        guard case .current(_, _, let range, let start, let end) = resolution, let entry = entries[citation.entry] else {
            return .failure(ThreadQuoteError(id: IndexedPassage.id(entry: citation.entry, range: citation.range), resolution: resolution))
        }
        return .success(IndexedPassage(
            id: IndexedPassage.id(entry: citation.entry, range: range), entry: citation.entry, range: range, context: range,
            audioStart: start, audioEnd: end, textFingerprint: entry.textFingerprint, timingFingerprint: entry.timingFingerprint
        ))
    }

    /// The current words of a passage, or nil if it can't be shown.
    func text(of passage: IndexedPassage) -> String? {
        if case .current(let text, _, _, _, _) = resolve(passage) { text } else { nil }
    }
}

struct ThreadQuoteError: Error {
    let id: String
    let resolution: Resolution
}
