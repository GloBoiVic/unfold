import Foundation
@testable import UnfoldKit

// Research prototype for issue #51. Not used by the app.

/// Where a thread starts: a question typed into search, or a passage the
/// person is looking at ("follow this thought").
enum ThreadSeed: Hashable, Sendable {
    case question(String)
    /// A passage ID (`<entry>@<location>+<length>`).
    case passage(String)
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
/// prototype never stores one.
struct UserLink: Hashable, Sendable {
    let from: String
    let to: String
    let createdAt: Date
}

/// One moment in a thread: the person's own words, where they are in the
/// transcript and audio, when they were said, and why they are here.
struct ThreadStop: Sendable {
    let passage: Passage
    let recordedAt: Date
    /// Earlier periods the quote itself names ("back in summer 2019").
    let eventDates: [DateInterval]
    /// Exactly the transcript's text at `passage.range`, checked when the thread was built.
    let quote: String
    let links: [ThreadLink]
    /// Relevance to the seed; only used to choose stops, never shown.
    let score: Double

    var entry: String { passage.entry }
    var isInferred: Bool { links.contains { !$0.isUserMade } }
}

/// A short, temporary, chronological list of passages about one thought.
/// It makes no claim about how the person changed; it only shows their words in order.
struct ThoughtThread: Sendable {
    enum Note: Hashable, Sendable {
        /// Nothing in the journal matched.
        case nothingFound
        /// Every stop falls in one period, so the thread can't show a development.
        case singlePeriod
        /// A passage named by a link no longer exists in its transcript (re-transcribed or deleted) and was left out.
        case staleLinkDropped(String)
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
            for period in DateScope.periods(in: String(match.output.1), calendar: calendar) where period.end <= recordedAt && !found.contains(period) {
                found.append(period)
            }
        }
        return found
    }
}

// MARK: Quotes

/// Turns a passage ID back into the person's words, checked against the
/// transcript as it is now. A passage whose transcript changed since the ID
/// was made (re-transcription) or whose entry is gone resolves to nil, so a
/// thread can't show words that are no longer there.
///
/// Note for the rebase onto #58: replace this with #58's stale-ID resolver
/// once it lands, so threads, search and answers resolve IDs the same way.
struct ThreadQuotes {
    let entries: [String: IndexableEntry]
    let maxWords: Int
    private var cache: [String: [String: Passage]] = [:]

    init(entries: [IndexableEntry], maxWords: Int) {
        self.entries = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        self.maxWords = maxWords
    }

    mutating func resolve(_ id: String) -> (passage: Passage, quote: String)? {
        guard let at = id.lastIndex(of: "@") else { return nil }
        let entryID = String(id[..<at])
        guard let entry = entries[entryID] else { return nil }
        if cache[entryID] == nil {
            let passages = PassageChunker.passages(entry: entryID, transcript: entry.transcript, timings: entry.timings, maxWords: maxWords)
            cache[entryID] = Dictionary(passages.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
        guard let passage = cache[entryID]?[id], let quote = QuoteLocator(entry.transcript).substring(passage.range) else { return nil }
        return (passage, quote)
    }

    func text(of passage: Passage) -> String? {
        entries[passage.entry].flatMap { QuoteLocator($0.transcript).substring(passage.range) }
    }
}
