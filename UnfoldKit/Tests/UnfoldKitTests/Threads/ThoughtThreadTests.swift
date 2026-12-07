import Foundation
import Testing
@testable import UnfoldKit

/// The Thought Threads prototype's promises (issue #51): stops are the
/// person's own words in date order, every link says where it came from and
/// whether Unfold or the person made it, stale passages are never shown, and
/// expansion stays bounded. Uses the fake embedder, so it runs in milliseconds.
@Suite("Thought Threads prototype", .serialized)
struct ThoughtThreadTests {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static let strategies: [ThreadOptions.Strategy] = [.hybrid, .spread, .associative(hops: 1, anchored: true), .associative(hops: 2, anchored: false)]

    @Test("Stops are in recording order, and every quote is exactly the transcript's words at its passage")
    func stopsAreOrderedOriginalWords() throws {
        let (builder, entries) = try Self.benchmarkBuilder()
        for strategy in Self.strategies {
            let thread = try builder.thread(.question("How have my feelings about living in Elsden changed?"), options: ThreadOptions(strategy: strategy))
            #expect(!thread.stops.isEmpty)
            #expect(thread.stops.map(\.recordedAt) == thread.stops.map(\.recordedAt).sorted())
            for stop in thread.stops {
                let entry = try #require(entries.first { $0.id == stop.entry })
                guard case .current(let text, let context, _, _, _) = builder.words(of: stop) else {
                    Issue.record("\(stop.passage.id) didn't resolve")
                    continue
                }
                #expect(QuoteLocator(entry.transcript).substring(stop.passage.range) == text)
                #expect(context.contains(text))
                #expect(stop.passage.id == "\(stop.entry)@\(stop.passage.range.location)+\(stop.passage.range.length)")
                #expect(stop.recordedAt == entry.recordedAt)
                // Synthetic timings: the audio position is that of the passage's first and last words.
                let start = try #require(stop.audioStart), end = try #require(stop.audioEnd)
                #expect(end > start)
                #expect(stop.audioStart == stop.passage.audioStart)
            }
            #expect(Set(thread.ranked) == Set(thread.stops.map(\.entry)))
            #expect(thread.stops.count <= 10)
        }
    }

    @Test("Every link names its kind and its source passages with their dates, and is marked inferred")
    func linksNameTheirSources() throws {
        let (builder, entries) = try Self.benchmarkBuilder()
        let recorded = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0.recordedAt) })
        var expansions = 0
        for strategy in Self.strategies {
            let thread = try builder.thread(.question("How did my view of leaving a steady job change over the years?"), options: ThreadOptions(strategy: strategy))
            for stop in thread.stops {
                #expect(!stop.links.isEmpty, "\(stop.passage.id) has no reason to be here")
                for link in stop.links {
                    #expect(link.origin == .inferred)
                    if link.kind == .matchesSeed {
                        #expect(link.sources.isEmpty)
                    } else {
                        expansions += 1
                        #expect(!link.sources.isEmpty)
                        for source in link.sources {
                            let entry = String(source.passage.prefix { $0 != "@" })
                            #expect(recorded[entry] == source.recordedAt)
                            #expect(entry != stop.entry, "a link should lead to another entry")
                        }
                    }
                }
            }
        }
        #expect(expansions > 0, "the associative strategies added nothing")
    }

    @Test("A link the person made is labelled as theirs and comes in whatever its score")
    func userLinksAreLabelled() throws {
        let entries = Self.smallJournal
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(entries)
        let builder = ThreadBuilder(index: index, entries: entries, reranker: WordHashEmbedder(), calendar: Self.utc)
        let start = try Self.citation(entries[0])
        let unrelated = try Self.citation(entries[5])
        let made = Date(timeIntervalSince1970: 1_800_000_000)
        let link = UserLink(from: start, to: unrelated, createdAt: made)

        for strategy in Self.strategies {
            let without = try builder.thread(.question("allotment"), options: ThreadOptions(strategy: strategy))
            #expect(!without.stops.contains { $0.entry == "t6" }, "the unrelated entry shouldn't match on its own")
            let with = try builder.thread(.question("allotment"), options: ThreadOptions(strategy: strategy), userLinks: [link])
            let stop = try #require(with.stops.first { $0.entry == "t6" && $0.passage.range == unrelated.range })
            guard case .current(let text, _, _, _, _) = builder.words(of: stop) else { Issue.record("not current"); continue }
            #expect(Fingerprint.quote(text) == unrelated.quoteFingerprint)
            #expect(stop.links.count == 1 && stop.links[0].kind == .userMade && stop.links[0].origin == .userMade(made))
            #expect(stop.links[0].sources.map(\.passage) == [IndexedPassage.id(entry: "t1", range: start.range)])
            #expect(!stop.isInferred)
            // Nothing Unfold inferred is ever presented as the person's.
            #expect(with.stops.flatMap(\.links).filter(\.isUserMade).count == 1)
        }
    }

    @Test("A passage whose transcript or timings changed is left out, never shown with the wrong words or audio")
    func stalePassagesAreDropped() throws {
        var entries = Self.smallJournal
        // Indexed before the changes below, as if sync hadn't run yet.
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(entries)
        let start = try Self.citation(entries[0])
        let old = try Self.citation(entries[1])
        let oldID = IndexedPassage.id(entry: "t2", range: old.range)
        // t2 is re-transcribed; t3 keeps its words but gets new timings.
        entries[1] = IndexableEntry(id: "t2", recordedAt: entries[1].recordedAt, transcript: "Re-transcribed: " + entries[1].transcript, timings: [])
        entries[2] = IndexableEntry(id: "t3", recordedAt: entries[2].recordedAt, transcript: entries[2].transcript, timings: entries[2].timings.map {
            WordTiming(range: $0.range, start: $0.start + 1, end: $0.end + 1)
        })
        let builder = ThreadBuilder(index: index, entries: entries, reranker: WordHashEmbedder(), calendar: Self.utc)

        for strategy in Self.strategies {
            let thread = try builder.thread(.question("allotment"), options: ThreadOptions(strategy: strategy, floor: nil), userLinks: [UserLink(from: start, to: old, createdAt: .now)])
            #expect(!thread.stops.contains { $0.entry == "t2" || $0.entry == "t3" })
            #expect(thread.notes.contains(.dropped(oldID, .stale(.retranscribed))))
            #expect(thread.notes.contains { if case .dropped(let id, .stale(.retimed)) = $0 { id.hasPrefix("t3@") } else { false } })
        }

        let seeded = try builder.thread(.passage(old))
        #expect(seeded.stops.isEmpty)
        #expect(seeded.notes == [.dropped(oldID, .stale(.retranscribed))])

        let gone = Citation(entry: "t99", range: QuoteRange(location: 0, length: 10), quoteFingerprint: "q", textFingerprint: "x", timingFingerprint: "y")
        #expect(try builder.thread(.passage(gone)).notes == [.dropped("t99@0+10", .missing)])
    }

    @Test("A person's link whose end in the thread has changed is dropped, even when the range still matches a current stop")
    func userLinkWithStaleNearEndIsDropped() throws {
        var entries = Self.smallJournal
        // The person linked t1 to t6, then t1 was re-transcribed: one word
        // changed, same length, so t1's first passage keeps its range.
        let start = try Self.citation(entries[0])
        let far = try Self.citation(entries[5])
        let changed = entries[0].transcript.replacingOccurrences(of: "broad", with: "small")
        entries[0] = IndexableEntry(id: "t1", recordedAt: entries[0].recordedAt, transcript: changed, timings: evenlyTimed(changed).words)
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(entries)
        let builder = ThreadBuilder(index: index, entries: entries, reranker: WordHashEmbedder(), calendar: Self.utc)
        let startID = IndexedPassage.id(entry: "t1", range: start.range)

        for strategy in Self.strategies {
            let thread = try builder.thread(.question("allotment"), options: ThreadOptions(strategy: strategy), userLinks: [UserLink(from: start, to: far, createdAt: .now)])
            // t1's current passage is in the thread with the same ID the link was made on...
            #expect(thread.stops.contains { $0.passage.id == startID })
            // ...but the words changed, so the link brings nothing in.
            #expect(!thread.stops.contains { $0.entry == "t6" })
            #expect(thread.stops.flatMap(\.links).allSatisfy { !$0.isUserMade })
            #expect(thread.notes.contains(.dropped(startID, .stale(.retranscribed))))
        }
    }

    @Test("The default options are the recommended thread: spread by year, topic only, no floor, no links")
    func defaultsAreTheRecommendation() {
        let options = ThreadOptions()
        #expect(options.strategy == .spread && options.topicOnly && options.floor == nil && options.maxStops == 10)
    }

    @Test("Spreading by period gives a quiet year a stop that plain search misses")
    func spreadingReachesQuietYears() throws {
        // One 2022 mention of the allotment, then a busy 2025.
        var entries = [Self.entry("q0", 2022, "Put my name down for an allotment today. The waiting list is two years, apparently.")]
        for i in 1...8 {
            entries.append(Self.entry("q\(i)", 2025, "Allotment again today. Allotment beans, allotment shed, allotment everything. Day \(i) of the allotment."))
        }
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(entries)
        let builder = ThreadBuilder(index: index, entries: entries, reranker: WordHashEmbedder(), calendar: Self.utc)
        let hybrid = try builder.thread(.question("allotment"), options: ThreadOptions(strategy: .hybrid, maxStops: 3))
        let spread = try builder.thread(.question("allotment"), options: ThreadOptions(strategy: .spread, maxStops: 3, floor: nil))
        #expect(!hybrid.stops.contains { $0.entry == "q0" })
        #expect(spread.stops.first?.entry == "q0")
        #expect(spread.stops.count == 3)
    }

    @Test("Expansion stays within its bounds: stops, stops per period and links per source")
    func expansionIsBounded() throws {
        let (builder, _) = try Self.benchmarkBuilder()
        for hops in [1, 2, 3] {
            let options = ThreadOptions(strategy: .associative(hops: hops, anchored: false), maxStops: 6, perPeriodCap: 2, linksPerSeed: 2)
            let thread = try builder.thread(.question("Which entries connect to the things Nan left me?"), options: options)
            #expect(thread.stops.count <= 6)
            let perYear = Dictionary(grouping: thread.stops) { Self.utc.component(.year, from: $0.recordedAt) }
            #expect(perYear.values.allSatisfy { $0.count <= 2 })
            for stop in thread.stops {
                let kinds = Dictionary(grouping: stop.links.filter { $0.kind != .matchesSeed }) { "\($0.kind)-\($0.sources.first?.passage ?? "")" }
                #expect(kinds.values.allSatisfy { $0.count == 1 }, "a link is repeated")
            }
        }
    }

    @Test("A thread says when nothing matched or everything falls in one period")
    func missingEvidenceIsNoted() throws {
        let entries = Self.smallJournal
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(entries)
        let builder = ThreadBuilder(index: index, entries: entries, reranker: WordHashEmbedder(), calendar: Self.utc)
        for strategy in Self.strategies {
            let nothing = try builder.thread(.question("submarine"), options: ThreadOptions(strategy: strategy))
            #expect(nothing.stops.isEmpty && nothing.notes == [.nothingFound])
            let once = try builder.thread(.question("bakery"), options: ThreadOptions(strategy: strategy, floor: 0.99))
            #expect(once.stops.map(\.entry) == ["t5"])
            #expect(once.notes.contains(.singlePeriod))
        }
    }

    @Test("Event dates come only from explicit earlier periods")
    func eventDatesAreExplicitAndEarlier() throws {
        let recorded = try #require(MemoryBenchmark.recordedDate("2026-01-11T21:35:00"))
        func years(_ text: String) -> [String] {
            EventDates.read(in: text, recordedAt: recorded, calendar: Self.utc).map {
                let c = Self.utc.dateComponents([.year, .month], from: $0.start)
                let months = Self.utc.dateComponents([.month], from: $0.start, to: $0.end).month!
                return "\(c.year!)-\(c.month!)+\(months)"
            }
        }
        #expect(years("At Nan's funeral, in February 2023, Nell and I had a row.") == ["2023-2+1"])
        #expect(years("It's never been right since I came off the bike back in summer 2019.") == ["2019-6+3"])
        #expect(years("Things have been weird since February 2023.") == ["2023-2+1"])
        #expect(years("I started there in 2018.") == ["2018-1+12"])
        #expect(years("Then list every entry from 2023.").isEmpty, "only after 'in' or 'since'")
        #expect(years("Maybe we'll go to Japan in 2027.").isEmpty, "the future isn't an event date")
        #expect(years("In January 2026 I mostly slept.").isEmpty, "a period that includes the recording isn't earlier")
        #expect(years("Two years ago I'd have said no.").isEmpty, "relative dates aren't read")
    }

    @Test("A Trace question is followed by its topic, without the words that ask about change")
    func topicDropsFraming() {
        func content(_ text: String) -> [String] { QuoteLocator.words(in: text).map(\.key).filter { !KeywordBaseline.stopWords.contains($0) } }
        #expect(content(ThreadTopic.topic(of: "How did my view of leaving a steady job change over the years?")) == ["leaving", "steady", "job"])
        #expect(content(ThreadTopic.topic(of: "How did things between me and my sister Nell change?")) == ["sister", "nell"])
        #expect(ThreadTopic.topic(of: "When did I give up coffee?") == "When did I give up coffee?")
        // Nothing but framing: keep the question rather than search for nothing.
        #expect(ThreadTopic.topic(of: "How have things changed over time?") == "How have things changed over time?")
    }

    @Test("Names are capitalised words that don't start a sentence; uncommon words skip common ones")
    func namesAndUncommonWords() throws {
        let (builder, _) = try Self.benchmarkBuilder()
        #expect(builder.names(in: "Met Nell for a walk. Then I rang Theo on Friday, and Sam too.") == ["Nell", "Theo", "Sam"])
        let words = builder.uncommonWords(in: "I keep picking up my phone to ring her and then remembering the lighthouse.")
        #expect(words.contains("lighthouse"))
        #expect(!words.contains("then") && !words.contains("keep"))
    }

    // MARK: Fixtures

    /// The benchmark journal with synthetic timings (half a second per word),
    /// since the fictional journal has no audio.
    static func benchmarkEntries() throws -> [IndexableEntry] {
        let (journal, _) = try MemoryBenchmark.load()
        return journal.entries.map {
            IndexableEntry(id: $0.id, recordedAt: MemoryBenchmark.recordedDate($0.recordedAt)!, transcript: $0.transcript, timings: evenlyTimed($0.transcript).words)
        }
    }

    static func benchmarkBuilder(reranker: (any PassageEmbedder)? = WordHashEmbedder()) throws -> (ThreadBuilder, [IndexableEntry]) {
        let entries = try benchmarkEntries()
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(entries)
        return (ThreadBuilder(index: index, entries: entries, reranker: reranker, calendar: utc), entries)
    }

    /// The entry's first passage, cited as #58 cites passages.
    static func citation(_ entry: IndexableEntry) throws -> Citation {
        let passage = try #require(PassageChunker.passages(entry: entry.id, transcript: entry.transcript, timings: entry.timings, maxWords: 40).first)
        return try #require(Citation(passage: passage, in: entry))
    }

    static func entry(_ id: String, _ year: Int, _ text: String, month: Int = 6) -> IndexableEntry {
        let date = utc.date(from: DateComponents(year: year, month: month, day: 1 + (Int(id.dropFirst()) ?? 0) % 27, hour: 20))!
        return IndexableEntry(id: id, recordedAt: date, transcript: text, timings: evenlyTimed(text).words)
    }

    static let smallJournal: [IndexableEntry] = [
        entry("t1", 2022, "Started at the allotment this morning. Planted broad beans along the fence."),
        entry("t2", 2023, "The allotment flooded. Lost all the beans. Thinking of giving it up."),
        entry("t3", 2024, "Allotment is going well again, the new raised beds drain properly."),
        entry("t4", 2025, "Handed the allotment keys to the next person on the list. A bit sad."),
        entry("t5", 2025, "Rafa says Quillfeather is the best bakery on the coast.", month: 9),
        entry("t6", 2026, "Stormy night. Sat in the kitchen with candles and played cards."),
    ]
}
