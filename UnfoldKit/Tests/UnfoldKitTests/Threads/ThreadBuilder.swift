import Foundation
@testable import UnfoldKit

// Research prototype for issue #51. Not used by the app.

struct ThreadOptions: Sendable {
    enum Strategy: Hashable, Sendable {
        /// #58's recommended search (keyword + dates + re-rank 30), its top
        /// entries shown in date order. Nothing spreads them across time.
        case hybrid
        /// Candidates gathered per period, re-ranked by meaning, then the best
        /// passage of each period that clears the floor, filled up to `maxStops`.
        case spread
        /// `spread`, plus up to `hops` rounds of links from the best passages
        /// to others (shared uncommon words, shared names, the periods they
        /// talk about, similar meaning). `anchored`: a linked passage must
        /// still clear the floor against the seed itself; otherwise it
        /// inherits its source's score and links alone decide.
        case associative(hops: Int, anchored: Bool)
    }

    var strategy: Strategy = .spread
    var maxStops = 10
    /// Keyword passages considered at all.
    var keywordDepth = 300
    /// Best keyword passages always re-ranked (as in #58).
    var globalDepth = 30
    /// Best keyword passages per period also re-ranked, so quiet years get a look.
    var perPeriodDepth = 6
    /// Most stops from one period.
    var perPeriodCap = 3
    /// A stop's meaning score must reach this share of the best one's.
    /// Nil (no floor) is the recommended setting; see thought-threads.md.
    var floor: Double? = nil
    /// Passages links start from, per hop.
    var seeds = 4
    /// Passages each link type may add per source passage.
    var linksPerSeed = 4
    /// Unanchored links: a linked passage's score is its source's times this.
    var decay = 0.8
    /// Similar-meaning links compare a source with every passage in the
    /// journal instead of only those already gathered: what a stored graph
    /// of passage-to-passage links would provide.
    var wholeJournalMeaning = false
    /// Drop the words that frame a Trace question ("how did my view of ...
    /// change over the years") and follow only its topic.
    var topicOnly = true
    /// A shared-words link needs at least this many uncommon words in common.
    var minimumSharedWords = 2
}

/// The topic of a Trace-style question: the question without the words that
/// ask about change over time, which otherwise match every "nothing has
/// changed" in the journal. Chosen as generic framing words, not for this journal.
enum ThreadTopic {
    static let framing: Set<String> = [
        "view", "views", "feel", "feeling", "feelings", "felt", "think", "thinking", "thought", "thoughts",
        "opinion", "opinions", "attitude", "change", "changed", "changes", "changing", "develop", "developed",
        "evolve", "evolved", "over", "years", "year", "time", "times", "things", "between", "way",
    ]

    static func topic(of question: String) -> String {
        let kept = question.split(whereSeparator: \.isWhitespace).filter { word in
            !framing.contains(QuoteLocator.words(in: String(word)).map(\.key).joined())
        }
        let topic = kept.joined(separator: " ")
        return QuoteLocator.words(in: topic).contains { !KeywordBaseline.stopWords.contains($0.key) } ? topic : question
    }
}

/// Builds Thought Threads from #58's passage index. Everything it computes
/// (scores, token vectors, links) lives only for one thread; nothing is stored.
final class ThreadBuilder {
    let index: RetrievalIndex
    let reranker: (any PassageEmbedder)?
    let calendar: Calendar
    /// Today, for questions with relative dates ("last summer").
    let now: Date
    private var quotes: ThreadQuotes
    private let entries: [String: IndexableEntry]
    private let years: [DateInterval]
    /// Number of entries each word appears in. In an app this is FTS5's vocabulary table.
    private let entryFrequency: [String: Int]
    private var tokens: [String: [[Float]]] = [:]
    /// Keep token vectors between threads, standing in for a stored graph's precomputation.
    var keepsTokens = false
    private var allPassages: [IndexedPassage]?

    init(index: RetrievalIndex, entries list: [IndexableEntry], reranker: (any PassageEmbedder)?, calendar: Calendar, now: Date = .now) {
        self.index = index
        self.reranker = reranker
        self.calendar = calendar
        self.now = now
        quotes = ThreadQuotes(entries: list)
        entries = quotes.entries
        var frequency: [String: Int] = [:]
        for entry in list { for word in Set(QuoteLocator.words(in: entry.transcript).map(\.key)) { frequency[word, default: 0] += 1 } }
        entryFrequency = frequency
        let dates = list.map(\.recordedAt)
        if let first = dates.min(), let last = dates.max() {
            let from = calendar.component(.year, from: first), to = calendar.component(.year, from: last)
            years = (from...to).compactMap { year in
                calendar.date(from: DateComponents(year: year, month: 1, day: 1)).flatMap { start in
                    calendar.date(byAdding: .year, value: 1, to: start).map { DateInterval(start: start, end: $0) }
                }
            }
        } else {
            years = []
        }
    }

    private struct Candidate {
        var passage: IndexedPassage
        var keywordRank: Int?
        var meaning: Double?
        var links: [ThreadLink] = []
        /// Unanchored links only: score handed down from the source passage.
        var inherited: Double?
        var score = 0.0
    }

    /// The words of a stop, for display: always from #58's resolver, checked
    /// against the entry as it is now, never from anything the thread kept.
    func words(of stop: ThreadStop) -> Resolution {
        quotes.resolve(stop.passage)
    }

    func thread(_ seed: ThreadSeed, options: ThreadOptions = ThreadOptions(), userLinks: [UserLink] = []) throws -> ThoughtThread {
        if !keepsTokens { tokens = [:] }
        var notes: [ThoughtThread.Note] = []
        let text: String
        var seedPassage: IndexedPassage?
        switch seed {
        case .question(let question):
            text = options.topicOnly ? ThreadTopic.topic(of: question) : question
        case .passage(let citation):
            switch quotes.passage(for: citation) {
            case .failure(let error):
                return ThoughtThread(seed: seed, stops: [], ranked: [], notes: [.dropped(error.id, error.resolution)])
            case .success(let passage):
                text = quotes.text(of: passage) ?? ""
                seedPassage = passage
            }
        }

        var chosen: [Candidate]
        if options.strategy == .hybrid {
            let hits = try index.search(text, options: SearchOptions(rerank: reranker != nil, dates: true, rerankDepth: 30), reranker: reranker, limit: options.maxStops, now: now, calendar: calendar)
            chosen = hits.enumerated().compactMap { rank, hit in
                hit.passages.first.map { Candidate(passage: $0, keywordRank: rank, links: [ThreadLink(kind: .matchesSeed, origin: .inferred, sources: [], score: nil)], score: 1 / Double(rank + 1)) }
            }
            if let seedPassage {
                chosen.removeAll { $0.passage.entry == seedPassage.entry }
                chosen = Array(([Candidate(passage: seedPassage, links: [ThreadLink(kind: .matchesSeed, origin: .inferred, sources: [], score: nil)], score: 2)] + chosen).prefix(options.maxStops))
            }
        } else {
            chosen = try gather(text: text, seedPassage: seedPassage, options: options)
        }

        // The person's own links come in whatever their score, labelled as theirs.
        var ranked = chosen
        for stop in chosen {
            for link in userLinks {
                // Both ends must still be the words the person linked: the
                // end in the thread must resolve to this very stop, the other
                // must resolve at all. A stale end drops the whole link.
                let ends = [link.from, link.to]
                guard ends.contains(where: { $0.entry == stop.passage.entry && $0.range == stop.passage.range }) else { continue }
                let resolved = ends.map { quotes.passage(for: $0) }
                var failed = false
                for case .failure(let error) in resolved {
                    if !notes.contains(.dropped(error.id, error.resolution)) { notes.append(.dropped(error.id, error.resolution)) }
                    failed = true
                }
                guard !failed, case .success(let first) = resolved[0], case .success(let second) = resolved[1] else { continue }
                let near = first.id == stop.passage.id ? first : second.id == stop.passage.id ? second : nil
                guard let near else { continue }
                let other = near.id == first.id ? second : first
                let userLink = ThreadLink(kind: .userMade, origin: .userMade(link.createdAt), sources: [source(stop.passage)], score: nil)
                if let at = ranked.firstIndex(where: { $0.passage.id == other.id }) {
                    ranked[at].links.append(userLink)
                } else {
                    ranked.append(Candidate(passage: other, links: [userLink]))
                }
            }
        }

        var stops: [ThreadStop] = []
        for candidate in ranked {
            // Every quote is checked against the transcript and timings as they are now.
            let resolution = quotes.resolve(candidate.passage)
            guard case .current(let quote, _, _, let audioStart, let audioEnd) = resolution, let recorded = entries[candidate.passage.entry]?.recordedAt else {
                notes.append(.dropped(candidate.passage.id, resolution))
                continue
            }
            stops.append(ThreadStop(
                passage: candidate.passage,
                recordedAt: recorded,
                eventDates: EventDates.read(in: quote, recordedAt: recorded, calendar: calendar),
                audioStart: audioStart,
                audioEnd: audioEnd,
                links: candidate.links,
                score: candidate.score
            ))
        }
        let rankedEntries = stops.map(\.entry)
        stops.sort { ($0.recordedAt, $0.passage.range.location) < ($1.recordedAt, $1.passage.range.location) }
        if stops.isEmpty { notes.append(.nothingFound) }
        else if Set(stops.map { calendar.component(.year, from: $0.recordedAt) }).count == 1 { notes.append(.singlePeriod) }
        return ThoughtThread(seed: seed, stops: stops, ranked: rankedEntries, notes: notes)
    }

    // MARK: Spread and associative

    private func gather(text: String, seedPassage: IndexedPassage?, options: ThreadOptions) throws -> [Candidate] {
        let seedLink = ThreadLink(kind: .matchesSeed, origin: .inferred, sources: [], score: nil)
        let keywordRows = try index.keywordRanking(text, depth: options.keywordDepth)
        let byRow = try index.passages(keywordRows)
        let keyword = keywordRows.compactMap { byRow[$0] }.filter { $0.entry != seedPassage?.entry }
        let keywordRank = Dictionary(keyword.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let periods = seedPassage == nil ? namedPeriods(in: text) ?? years : years

        var pool: [String: Candidate] = [:]
        func add(_ passage: IndexedPassage) {
            guard pool[passage.id] == nil, period(of: passage.entry, in: periods) != nil else { return }
            pool[passage.id] = Candidate(passage: passage, keywordRank: keywordRank[passage.id], links: [seedLink])
        }
        keyword.prefix(options.globalDepth).forEach(add)
        for p in periods.indices {
            keyword.filter { period(of: $0.entry, in: periods) == p }.prefix(options.perPeriodDepth).forEach(add)
        }

        let query = try reranker?.tokenVectors(for: text, contentOnly: true) ?? []
        for id in Array(pool.keys) {
            let passage = pool[id]!.passage
            pool[id]?.meaning = try meaning(query, passage)
        }
        score(&pool)

        if case .associative(let hops, let anchored) = options.strategy {
            let queryWords = Set(QuoteLocator.words(in: text).map(\.key))
            var frontier = top(pool, options.seeds)
            if let seedPassage { frontier.insert(Candidate(passage: seedPassage, score: 1), at: 0) }
            for _ in 0..<hops {
                var added: [String] = []
                for from in frontier {
                    for (passage, link) in try links(from: from.passage, queryWords: queryWords, pool: pool, options: options) {
                        guard passage.entry != from.passage.entry, passage.entry != seedPassage?.entry,
                              period(of: passage.entry, in: periods) != nil else { continue }
                        if pool[passage.id] == nil {
                            pool[passage.id] = Candidate(passage: passage, keywordRank: keywordRank[passage.id])
                            pool[passage.id]?.meaning = anchored ? try meaning(query, passage) : nil
                            if !anchored { pool[passage.id]?.inherited = from.score * options.decay }
                            added.append(passage.id)
                        }
                        if !pool[passage.id]!.links.contains(link) { pool[passage.id]?.links.append(link) }
                    }
                }
                score(&pool)
                frontier = Array(added.compactMap { pool[$0] }.sorted { $0.score > $1.score }.prefix(options.seeds))
                if frontier.isEmpty { break }
            }
        }

        let best = pool.values.compactMap(\.meaning).max()
        func clears(_ c: Candidate) -> Bool {
            if c.inherited != nil, c.meaning == nil { return true }
            guard let floor = options.floor else { return true }
            guard let best, let meaning = c.meaning else { return c.keywordRank != nil }
            return meaning >= best * floor
        }
        // The best passage of each entry stands for it.
        var byEntry: [String: Candidate] = [:]
        for c in pool.values where byEntry[c.passage.entry].map({ c.score > $0.score }) ?? true { byEntry[c.passage.entry] = c }
        let order = byEntry.values.sorted { $0.score != $1.score ? $0.score > $1.score : $0.passage.id < $1.passage.id }

        // One stop per period first, then the strongest of the rest.
        var picks: [Candidate] = []
        for p in periods.indices {
            if let first = order.first(where: { period(of: $0.passage.entry, in: periods) == p && clears($0) }) { picks.append(first) }
        }
        picks.sort { $0.score > $1.score }
        let room = options.maxStops - (seedPassage == nil ? 0 : 1)
        picks = Array(picks.prefix(room))
        var perPeriod: [Int: Int] = [:]
        for c in picks { perPeriod[period(of: c.passage.entry, in: periods)!, default: 0] += 1 }
        for c in order where picks.count < room && clears(c) && !picks.contains(where: { $0.passage.entry == c.passage.entry }) {
            let p = period(of: c.passage.entry, in: periods)!
            guard perPeriod[p, default: 0] < options.perPeriodCap else { continue }
            perPeriod[p, default: 0] += 1
            picks.append(c)
        }
        if let seedPassage { picks.insert(Candidate(passage: seedPassage, links: [seedLink], score: 1), at: 0) }
        return picks
    }

    /// Fused score: reciprocal rank of keyword and meaning order (k = 60, as in #58),
    /// or the inherited score for unanchored links.
    private func score(_ pool: inout [String: Candidate]) {
        let byMeaning = pool.values.filter { $0.meaning != nil }.sorted { $0.meaning! != $1.meaning! ? $0.meaning! > $1.meaning! : $0.passage.id < $1.passage.id }
        let meaningRank = Dictionary(byMeaning.enumerated().map { ($1.passage.id, $0) }, uniquingKeysWith: { first, _ in first })
        for id in pool.keys {
            let c = pool[id]!
            var s = 0.0
            if let k = c.keywordRank { s += 1 / (60 + Double(k + 1)) }
            if let m = meaningRank[id] { s += 1 / (60 + Double(m + 1)) }
            pool[id]?.score = max(s, c.inherited ?? 0)
        }
    }

    private func top(_ pool: [String: Candidate], _ count: Int) -> [Candidate] {
        var seen = Set<String>()
        return pool.values.sorted { $0.score != $1.score ? $0.score > $1.score : $0.passage.id < $1.passage.id }
            .filter { seen.insert($0.passage.entry).inserted }
            .prefix(count).map { $0 }
    }

    // MARK: Links

    /// Passages linked to `from`, each with the link that found it.
    private func links(from: IndexedPassage, queryWords: Set<String>, pool: [String: Candidate], options: ThreadOptions) throws -> [(IndexedPassage, ThreadLink)] {
        guard let text = quotes.text(of: from), let recorded = entries[from.entry]?.recordedAt else { return [] }
        let origin = [source(from)]
        var found: [(IndexedPassage, ThreadLink)] = []

        // Shared uncommon words: the source's rarest words that appear in at least one other entry.
        let rare = uncommonWords(in: text).filter { !queryWords.contains($0) }.prefix(6)
        if !rare.isEmpty {
            let rows = try index.keywordRanking(rare.joined(separator: " "), depth: options.linksPerSeed * 3)
            let passages = try index.passages(rows)
            var count = 0
            for row in rows {
                guard count < options.linksPerSeed, let p = passages[row], p.entry != from.entry, let other = quotes.text(of: p) else { continue }
                let shared = Set(QuoteLocator.words(in: other).map(\.key)).intersection(rare)
                guard shared.count >= options.minimumSharedWords else { continue }
                found.append((p, ThreadLink(kind: .sharedWords(shared.sorted { (entryFrequency[$0] ?? 0, $0) < (entryFrequency[$1] ?? 0, $1) }), origin: .inferred, sources: origin, score: nil)))
                count += 1
            }
        }

        // Shared names.
        for name in names(in: text).filter({ !queryWords.contains($0.lowercased()) }).prefix(2) {
            let rows = try index.keywordRanking(name, depth: options.linksPerSeed + 2)
            let passages = try index.passages(rows)
            for p in rows.compactMap({ passages[$0] }).filter({ $0.entry != from.entry }).prefix(options.linksPerSeed) {
                found.append((p, ThreadLink(kind: .sharedName(name), origin: .inferred, sources: origin, score: nil)))
            }
        }

        // The periods the source talks about: entries recorded then.
        for period in EventDates.read(in: text, recordedAt: recorded, calendar: calendar) {
            let then = entries.values.filter { period.contains($0.recordedAt) }.map(\.id).sorted()
            var candidates: [IndexedPassage] = []
            for id in then { candidates += try index.allPassages(of: id) }
            let sourceTokens = try reranker?.tokenVectors(for: text, contentOnly: true) ?? []
            let scored = try candidates.map { ($0, try meaning(sourceTokens, $0) ?? 0) }.sorted { $0.1 > $1.1 }
            for (p, s) in scored.prefix(options.linksPerSeed) {
                found.append((p, ThreadLink(kind: .samePeriod(period), origin: .inferred, sources: origin, score: s)))
            }
        }

        // Similar meaning, among passages already gathered (late interaction, passage to passage).
        if reranker != nil {
            let sourceTokens = try reranker!.tokenVectors(for: text, contentOnly: true)
            let candidates = options.wholeJournalMeaning ? try everyPassage() : pool.values.map(\.passage)
            let scored = try candidates.filter { $0.entry != from.entry }
                .map { ($0, try meaning(sourceTokens, $0) ?? 0) }
                .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.id < $1.0.id }
            for (p, s) in scored.prefix(options.linksPerSeed) {
                found.append((p, ThreadLink(kind: .similarMeaning, origin: .inferred, sources: origin, score: s)))
            }
        }
        return found
    }

    /// Content words in at most 5% of entries but more than one, rarest first.
    func uncommonWords(in text: String) -> [String] {
        let limit = max(2, entries.count / 20)
        var seen = Set<String>()
        return QuoteLocator.words(in: text).map(\.key)
            .filter { $0.count > 3 && !KeywordBaseline.stopWords.contains($0) && $0.allSatisfy(\.isLetter) && seen.insert($0).inserted }
            .filter { (2...limit).contains(entryFrequency[$0] ?? 0) }
            .sorted { (entryFrequency[$0] ?? 0, $0) < (entryFrequency[$1] ?? 0, $1) }
    }

    /// Capitalised words that don't start a sentence: names, as speech recognition writes them.
    func names(in text: String) -> [String] {
        var result: [String] = []
        for word in QuoteLocator.words(in: text) {
            let original = String(text[word.range])
            guard let first = original.first, first.isUppercase, original.count > 1, !Self.notNames.contains(word.key) else { continue }
            let before = text[..<word.range.lowerBound].last { !$0.isWhitespace }
            guard let before, !".!?".contains(before) else { continue }
            if !result.contains(original) { result.append(original) }
        }
        return result
    }

    private static let notNames: Set<String> = [
        "i", "im", "ive", "id", "ill", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "mondays", "tuesdays", "wednesdays", "thursdays", "fridays", "saturdays", "sundays",
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
        "christmas", "okay", "ok",
    ]

    // MARK: Helpers

    private func everyPassage() throws -> [IndexedPassage] {
        if let allPassages { return allPassages }
        let all = try entries.keys.sorted().flatMap { try index.allPassages(of: $0) }
        allPassages = all
        return all
    }

    private func source(_ passage: IndexedPassage) -> ThreadLink.Source {
        ThreadLink.Source(passage: passage.id, recordedAt: entries[passage.entry]?.recordedAt ?? .distantPast)
    }

    /// Late interaction (as in #58): each query token's best match in the passage, averaged.
    private func meaning(_ query: [[Float]], _ passage: IndexedPassage) throws -> Double? {
        guard let reranker, !query.isEmpty else { return nil }
        if tokens[passage.id] == nil { tokens[passage.id] = try reranker.tokenVectors(for: quotes.text(of: passage) ?? "", contentOnly: false) }
        let passageTokens = tokens[passage.id]!
        guard !passageTokens.isEmpty else { return 0 }
        var total: Float = 0
        for q in query {
            var best: Float = -1
            for t in passageTokens { best = max(best, dot(q, t)) }
            total += best
        }
        return Double(total / Float(query.count))
    }

    /// Periods the question names that have recordings, oldest first; nil if none.
    private func namedPeriods(in text: String) -> [DateInterval]? {
        let named = ((try? index.namedPeriods(in: text, now: now, calendar: calendar)) ?? []).map(\.interval)
        return named.isEmpty ? nil : named.sorted { $0.start < $1.start }
    }

    private func period(of entry: String, in periods: [DateInterval]) -> Int? {
        guard let date = entries[entry]?.recordedAt else { return nil }
        return periods.firstIndex { $0.contains(date) && date < $0.end }
    }
}
