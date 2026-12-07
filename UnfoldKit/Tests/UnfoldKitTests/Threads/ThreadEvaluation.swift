import Foundation
import Testing
@testable import UnfoldKit

/// Measures Thought Thread strategies on the #49 benchmark (issue #51).
/// Opt-in, because it needs Apple's contextual embedding assets and takes minutes:
///
///     UNFOLD_THREADS_EVAL=1 swift test -c release -Xswiftc -enable-testing --filter ThreadEvaluation
///
/// UNFOLD_THREADS_SCALE=1 also times threads on a five-year synthetic journal.
/// UNFOLD_THREADS_REPORT=path saves the report. Results are in
/// `docs/research/thought-threads.md`.
@Suite("Thought Thread evaluation", .serialized, .enabled(if: ProcessInfo.processInfo.environment["UNFOLD_THREADS_EVAL"] != nil))
struct ThreadEvaluation {
    static let variants: [(name: String, options: ThreadOptions, graph: Bool)] = [
        ("Hybrid (#58), question as asked", ThreadOptions(strategy: .hybrid, topicOnly: false), false),
        ("Hybrid (#58), topic only", ThreadOptions(strategy: .hybrid), false),
        ("Spread by year, no floor", ThreadOptions(strategy: .spread, floor: nil), false),
        ("Spread by year, floor 0.80", ThreadOptions(strategy: .spread, floor: 0.80), false),
        ("Spread by year, floor 0.85", ThreadOptions(strategy: .spread, floor: 0.85), false),
        ("Spread by year, floor 0.90", ThreadOptions(strategy: .spread, floor: 0.90), false),
        ("Spread by year, no floor, keywords only (no embedding assets)", ThreadOptions(strategy: .spread, floor: nil), false),
        ("Spread by year, floor 0.85, question as asked", ThreadOptions(strategy: .spread, floor: 0.85, topicOnly: false), false),
        ("Associative, 1 hop, anchored, floor 0.85", ThreadOptions(strategy: .associative(hops: 1, anchored: true), floor: 0.85), false),
        ("Associative, 2 hops, anchored, floor 0.85", ThreadOptions(strategy: .associative(hops: 2, anchored: true), floor: 0.85), false),
        ("Associative, 1 hop, unanchored, floor 0.85 for matched passages", ThreadOptions(strategy: .associative(hops: 1, anchored: false), floor: 0.85), false),
        ("Associative + whole-journal meaning links (graph upper bound), floor 0.85", ThreadOptions(strategy: .associative(hops: 1, anchored: true), floor: 0.85, wholeJournalMeaning: true), true),
    ]

    static let utc = ThoughtThreadTests.utc

    /// Ambiguous names, labelled by reading the journal (not part of the answer key).
    static let ambiguity: [(question: String, name: String, right: Set<String>, wrong: Set<String>)] = [
        ("What has Juniper the cat been up to over the years?", "Juniper",
         ["m011", "m015", "m037", "m044", "m045", "m048", "m051", "m088", "m099", "m104", "m111", "m115"], ["m012", "m096"]),
        ("What happened with the Juniper cafe on Fenwick Street?", "Juniper",
         ["m012", "m096"], ["m011", "m015", "m037", "m044", "m045", "m048", "m051", "m088", "m099", "m104", "m111", "m115"]),
        ("What has Sam from work said over the years?", "Sam",
         ["m024", "m025", "m056", "m080", "m102", "m106", "m113"], ["m021", "m081"]),
        ("What has my cousin Sam been like over the years?", "Sam",
         ["m021", "m081"], ["m024", "m025", "m056", "m080", "m102", "m106", "m113"]),
    ]

    @Test("Thread quality, links, speed and memory on the benchmark journal")
    func benchmark() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let embedder = try #require(ContextualEmbedder(), "Apple's contextual embedding assets aren't on this Mac")
        let entries = try ThoughtThreadTests.benchmarkEntries()
        let index = try RetrievalIndex(url: RetrievalIndexTests.temporaryFile(), maxWords: 40, embedder: nil)
        try index.sync(entries)
        let clock = ContinuousClock()
        let f = BenchmarkRunTests.f
        let ms = BenchmarkRunTests.ms
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })

        var targets = """
        # Thought Threads evaluation (#51)

        Journal version \(journal.version), answer key version \(key.version). 40-word passages, keyword index from #58, NLContextualEmbedding \(embedder.identifier).
        Each thread is at most 10 stops. Search targets are scored on the thread's entries in the order they were chosen; time and contradiction coverage look at the whole thread.

        ## Against the targets (all 43 questions)

        | Strategy | Recall@5 | Recall@10 | Precision@R | Time cov. | Contra. cov. | Decoy rate | Decoys (answerable) | Median / p95 ms | Memory change |
        | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |

        """
        var threads = "\n## Thread measures\n\nTrace: 5 questions. Passage time cov.: share of periods whose shown quote overlaps the key's passage. Stop precision: share of stops that are key evidence entries (required or optional). Contradiction: every side in the thread (entry / shown quote). Retrospective: of the 6 key evidence passages with an event date (m067 and m100 each used by two questions; m098 says on Friday, a relative date), how many are in the thread and carry that event date.\n\n| Strategy | Time cov. | Passage time cov. | Stop precision (Trace) | Decoys in Trace threads | Contradictions entry / quote | Retrospective in thread / dated | Stops (mean) | Missing-answer threads with stops |\n| --- | --- | --- | --- | --- | --- | --- | --- | --- |\n"
        var seeded = "\n## Threads started from a passage\n\nSeed: the key's anchor passage for Connect questions, otherwise the earliest required passage. Coverage of the question's other required groups (entry / shown quote).\n\n| Strategy | Trace (5) | Compare (5) | Connect (4) |\n| --- | --- | --- | --- |\n"
        var ambiguityTable = "\n## Ambiguous names\n\nStops whose entry mentions the name: right referent / wrong referent (labels from reading the journal).\n\n| Strategy | " + Self.ambiguity.map(\.question).joined(separator: " | ") + " |\n| --- |" + String(repeating: " --- |", count: Self.ambiguity.count) + "\n"
        var linkQuality = "\n## Link quality\n\nStops that are in a thread only because of a link (not matched by the question), over the 14 Trace, Compare and Connect questions: how many are key evidence for that question.\n\n| Strategy | Link kind | Stops added | Key evidence | Share |\n| --- | --- | --- | --- | --- |\n"
        var perQuestion = "\n## Trace questions, per strategy (time coverage, stops)\n\n| Strategy | " + key.questions.filter { $0.mode == .trace }.map(\.id).joined(separator: " | ") + " |\n| --- |" + String(repeating: " --- |", count: 5) + "\n"
        var examples = ""

        // Sanity check: #58's search called directly, scored the same way.
        var direct: RetrievalScores.Run = [:]
        for question in key.questions {
            direct[question.id] = try index.search(question.question, options: SearchOptions(rerank: true, dates: true, rerankDepth: 30), reranker: embedder, limit: 10, now: DateScopeTests.now, calendar: Self.utc).map(\.entry)
        }
        let d = RetrievalScores(key: key, run: direct)
        targets += "| #58 search called directly (check) | \(f(d.recallAt5)) | \(f(d.recallAt10)) | \(f(d.precisionAtR)) | \(f(d.timeCoverage)) | \(f(d.contradictionCoverage)) | \(f(d.decoyRate)) | | | |\n"

        for variant in Self.variants {
            let keywordsOnly = variant.name.contains("keywords only")
            let builder = ThreadBuilder(index: index, entries: entries, reranker: keywordsOnly ? nil : embedder, calendar: Self.utc, now: DateScopeTests.now)
            builder.keepsTokens = variant.graph
            var graphNote = ""
            if variant.graph {
                // The stored graph's precomputation: every passage's token vectors.
                let t = clock.now
                _ = try builder.thread(.question("warm up every passage"), options: ThreadOptions(strategy: .associative(hops: 1, anchored: true), seeds: 1, wholeJournalMeaning: true))
                graphNote = " (precomputing every passage's token vectors took \(ms(clock.now - t)) ms, not counted)"
            }
            _ = try builder.thread(.question(key.questions[0].question), options: variant.options)
            let memoryBefore = BenchmarkRunTests.memoryFootprint()
            var run: RetrievalScores.Run = [:]
            var built: [String: ThoughtThread] = [:]
            var times: [Duration] = []
            for question in key.questions {
                let t = clock.now
                let thread = try builder.thread(.question(question.question), options: variant.options)
                times.append(clock.now - t)
                built[question.id] = thread
                run[question.id] = thread.ranked
            }
            let memoryAfter = BenchmarkRunTests.memoryFootprint()
            let s = RetrievalScores(key: key, run: run)
            let answerableDecoys = key.questions.filter { !$0.decoys.isEmpty && $0.expect != .abstain }
            let decoysAnswerable = RetrievalScores.mean(answerableDecoys.map { RetrievalScores.decoyFirst(in: $0, ranked: run[$0.id] ?? []) ? 1 : 0 })
            targets += "| \(variant.name) | \(f(s.recallAt5)) | \(f(s.recallAt10)) | \(f(s.precisionAtR)) | \(f(s.timeCoverage)) | \(f(s.contradictionCoverage)) | \(f(s.decoyRate)) | \(f(decoysAnswerable)) | \(ms(BenchmarkRunTests.median(times))) / \(ms(BenchmarkRunTests.percentile(times, 0.95)))\(graphNote) | \((memoryAfter - memoryBefore) / 1024) KB |\n"

            // Thread measures.
            let trace = key.questions.filter { $0.mode == .trace && $0.expect != .abstain }
            let passageCoverage = RetrievalScores.mean(trace.map { Self.groupCoverage($0, built[$0.id]!, quotes: true, excluding: nil) })
            let stops = trace.flatMap { q in built[q.id]!.stops.map { (q, $0) } }
            let precision = stops.isEmpty ? 0 : Double(stops.filter { $0.0.relevantEntries.contains($0.1.entry) }.count) / Double(stops.count)
            let decoys = trace.reduce(0) { total, q in total + built[q.id]!.stops.filter { s in q.decoys.contains { $0.entry == s.entry } }.count }
            let contradictions = key.questions.filter { $0.covers.contains(.contradiction) && $0.expect != .abstain }
            let contraEntry = contradictions.filter { Self.groupCoverage($0, built[$0.id]!, quotes: false, excluding: nil) == 1 }.count
            let contraQuote = contradictions.filter { Self.groupCoverage($0, built[$0.id]!, quotes: true, excluding: nil) == 1 }.count
            var retroIn = 0, retroDated = 0, retroTotal = 0
            for q in key.questions {
                for passage in q.evidence where passage.eventDate != nil {
                    retroTotal += 1
                    guard let stop = built[q.id]!.stops.first(where: { Self.overlaps($0, passage) }) else { continue }
                    retroIn += 1
                    let expected = Self.keyPeriod(passage.eventDate!)
                    if stop.eventDates.contains(where: { $0.intersects(expected) }) { retroDated += 1 }
                }
            }
            let missing = key.questions.filter { $0.expect == .abstain }
            let missingWithStops = missing.filter { !built[$0.id]!.stops.isEmpty }.count
            let meanStops = RetrievalScores.mean(key.questions.map { Double(built[$0.id]!.stops.count) })
            threads += "| \(variant.name) | \(f(s.timeCoverage)) | \(f(passageCoverage)) | \(f(precision)) | \(decoys) | \(contraEntry) of \(contradictions.count) / \(contraQuote) of \(contradictions.count) | \(retroIn) / \(retroDated) of \(retroTotal) | \(String(format: "%.1f", meanStops)) | \(missingWithStops) of \(missing.count) |\n"
            perQuestion += "| \(variant.name) | " + trace.map { q in "\(f(RetrievalScores.recall(of: q, in: built[q.id]!.ranked, top: 10))) (\(built[q.id]!.stops.count))" }.joined(separator: " | ") + " |\n"

            // Link quality: stops present only through a link.
            var kinds: [String: (added: Int, relevant: Int)] = [:]
            for q in key.questions where q.mode != .ask {
                for stop in built[q.id]!.stops where !stop.links.contains(where: { $0.kind == .matchesSeed }) {
                    for kind in Set(stop.links.map { Self.kindName($0.kind) }) {
                        kinds[kind, default: (0, 0)].added += 1
                        if q.relevantEntries.contains(stop.entry) { kinds[kind, default: (0, 0)].relevant += 1 }
                    }
                }
            }
            for (kind, counts) in kinds.sorted(by: { $0.key < $1.key }) {
                linkQuality += "| \(variant.name) | \(kind) | \(counts.added) | \(counts.relevant) | \(f(Double(counts.relevant) / Double(max(1, counts.added)))) |\n"
            }

            // Passage-seeded threads.
            var seededScores: [BenchmarkKey.Mode: [String]] = [:]
            for mode in [BenchmarkKey.Mode.trace, .compare, .connect] {
                var entryShares: [Double] = [], quoteShares: [Double] = []
                for q in key.questions where q.mode == mode && q.expect != .abstain {
                    guard let (seed, group) = Self.seedPassage(for: q, entries: byID) else { continue }
                    let thread = try builder.thread(.passage(seed), options: variant.options)
                    entryShares.append(Self.groupCoverage(q, thread, quotes: false, excluding: group))
                    quoteShares.append(Self.groupCoverage(q, thread, quotes: true, excluding: group))
                }
                seededScores[mode] = [f(RetrievalScores.mean(entryShares)), f(RetrievalScores.mean(quoteShares))]
            }
            seeded += "| \(variant.name) | \(seededScores[.trace]!.joined(separator: " / ")) | \(seededScores[.compare]!.joined(separator: " / ")) | \(seededScores[.connect]!.joined(separator: " / ")) |\n"

            // Ambiguous names.
            var cells: [String] = []
            for case let (question, name, right, wrong) in Self.ambiguity {
                let thread = try builder.thread(.question(question), options: variant.options)
                let mentioning = thread.stops.filter { byID[$0.entry]!.transcript.contains(name) }
                cells.append("\(mentioning.filter { right.contains($0.entry) }.count) / \(mentioning.filter { wrong.contains($0.entry) }.count)")
            }
            ambiguityTable += "| \(variant.name) | " + cells.joined(separator: " | ") + " |\n"

            // Small navigable examples.
            if ["Spread by year, no floor", "Spread by year, floor 0.85", "Associative, 1 hop, anchored, floor 0.85"].contains(variant.name) {
                examples += "\n## Example threads: \(variant.name)\n"
                for id in ["trace-01", "trace-05", "ask-20", "trace-04"] {
                    let q = key.questions.first { $0.id == id }!
                    examples += Self.render(built[id]!, with: builder, title: "\(id): \(q.question)", key: q)
                }
                let juniper = try builder.thread(.question(Self.ambiguity[0].question), options: variant.options)
                examples += Self.render(juniper, with: builder, title: "Ambiguity: \(Self.ambiguity[0].question)", key: nil)
                let con = key.questions.first { $0.id == "con-01" }!
                if let (seed, _) = Self.seedPassage(for: con, entries: byID) {
                    examples += Self.render(try builder.thread(.passage(seed), options: variant.options), with: builder, title: "Started from a passage (con-01 anchor, \(IndexedPassage.id(entry: seed.entry, range: seed.range)))", key: con)
                }
            }
        }

        let dates = Self.eventDateReport(entries: entries, key: key)
        let crowded = try Self.crowding(key: key, entries: entries, embedder: embedder)
        let output = targets + threads + perQuestion + crowded + seeded + ambiguityTable + linkQuality + dates + examples
        print(output)
        if let path = ProcessInfo.processInfo.environment["UNFOLD_THREADS_REPORT"] {
            try output.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    @Test(
        "Thread speed and memory on a five-year journal",
        .enabled(if: ProcessInfo.processInfo.environment["UNFOLD_THREADS_SCALE"] != nil)
    )
    func scale() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let embedder = try #require(ContextualEmbedder(), "Apple's contextual embedding assets aren't on this Mac")
        let entries = RetrievalEvaluation.syntheticJournal(from: journal, count: 3_650, wordsPerEntry: 250)
        let index = try RetrievalIndex(url: RetrievalIndexTests.temporaryFile(), maxWords: 40, embedder: nil)
        try index.sync(entries)
        let clock = ContinuousClock()
        let ms = BenchmarkRunTests.ms
        var report = "\n## Five-year synthetic journal\n\n\(entries.count) entries, \(try index.count("passages")) passages. Sentences remixed from the benchmark, so only speed and memory are meaningful. 43 threads per strategy.\n\n| Strategy | Median / p95 ms | Memory change |\n| --- | --- | --- |\n"
        var start = clock.now
        let builder = ThreadBuilder(index: index, entries: entries, reranker: embedder, calendar: Self.utc, now: DateScopeTests.now)
        report = "\nThread builder set-up (word frequencies for \(entries.count) entries): \(ms(clock.now - start)) ms.\n" + report
        for variant in Self.variants where !variant.graph && !variant.name.contains("keywords only") && [ThreadOptions.Strategy.hybrid, .spread, .associative(hops: 1, anchored: true), .associative(hops: 2, anchored: true)].contains(variant.options.strategy) && variant.options.topicOnly && (variant.options.strategy != .spread || variant.options.floor == nil || variant.options.floor == 0.85) {
            _ = try builder.thread(.question(key.questions[0].question), options: variant.options)
            let before = BenchmarkRunTests.memoryFootprint()
            var times: [Duration] = []
            for question in key.questions {
                start = clock.now
                _ = try builder.thread(.question(question.question), options: variant.options)
                times.append(clock.now - start)
            }
            let after = BenchmarkRunTests.memoryFootprint()
            report += "| \(variant.name) | \(ms(BenchmarkRunTests.median(times))) / \(ms(BenchmarkRunTests.percentile(times, 0.95))) | \((after - before) / 1024) KB |\n"
        }
        print(report)
        if let path = ProcessInfo.processInfo.environment["UNFOLD_THREADS_REPORT"] {
            let existing = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
            try (existing + report).write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    /// A busy period: each Trace question's most recent evidence entries are
    /// copied ten times through the same year (fictional copies with new IDs),
    /// as when someone talks about one thing a lot for a while. A copy counts
    /// as its original when scoring, so only crowding can lower coverage.
    static func crowding(key: BenchmarkKey, entries: [IndexableEntry], embedder: any PassageEmbedder) throws -> String {
        let questions = key.questions.filter { $0.mode == .trace && $0.requiredGroups.count >= 3 }
        let strategies: [(String, ThreadOptions)] = [
            ("Hybrid (#58), topic only", ThreadOptions(strategy: .hybrid)),
            ("Spread by year, no floor", ThreadOptions(strategy: .spread, floor: nil)),
            ("Spread by year, floor 0.85", ThreadOptions(strategy: .spread, floor: 0.85)),
        ]
        var cells = Array(repeating: [String](), count: strategies.count)
        var means = Array(repeating: [Double](), count: strategies.count)
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        for q in questions {
            let groups = Dictionary(grouping: q.evidence, by: \.group)
            let latest = groups.max { a, b in a.value.map { byID[$0.entry]!.recordedAt }.max()! < b.value.map { byID[$0.entry]!.recordedAt }.max()! }!
            var copies: [IndexableEntry] = []
            for original in Set(latest.value.map(\.entry)).sorted() {
                let source = byID[original]!
                let year = utc.component(.year, from: source.recordedAt)
                for k in 1...10 {
                    var date = utc.date(byAdding: .day, value: -9 * k, to: source.recordedAt)!
                    if utc.component(.year, from: date) != year { date = utc.date(byAdding: .day, value: 9 * k, to: source.recordedAt)! }
                    copies.append(IndexableEntry(id: "\(original)-c\(k)", recordedAt: date, transcript: source.transcript, timings: source.timings))
                }
            }
            let crowded = entries + copies
            let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
            try index.sync(crowded)
            let builder = ThreadBuilder(index: index, entries: crowded, reranker: embedder, calendar: utc, now: DateScopeTests.now)
            for (i, strategy) in strategies.enumerated() {
                let thread = try builder.thread(.question(q.question), options: strategy.1)
                let mapped = BenchmarkRunTests.unique(thread.ranked.map { String($0.split(separator: "-").first!) })
                let coverage = RetrievalScores.recall(of: q, in: mapped, top: 10)
                means[i].append(coverage)
                cells[i].append("\(BenchmarkRunTests.f(coverage)) (\(thread.stops.filter { stop in stop.entry.contains("-c") || latest.value.contains { $0.entry == stop.entry } }.count) of \(thread.stops.count) stops from the busy period)")
            }
        }
        var report = "\n## Crowded period stress test\n\nEach Trace question with three or more periods, with its latest period's evidence entries copied ten times within that year. Time coverage, copies counted as their originals.\n\n| Strategy | " + questions.map(\.id).joined(separator: " | ") + " | Mean |\n| --- |" + String(repeating: " --- |", count: questions.count + 1) + "\n"
        for (i, strategy) in strategies.enumerated() {
            report += "| \(strategy.0) | " + cells[i].joined(separator: " | ") + " | \(BenchmarkRunTests.f(RetrievalScores.mean(means[i]))) |\n"
        }
        return report
    }

    // MARK: Scoring helpers

    static func overlaps(_ stop: ThreadStop, _ passage: BenchmarkKey.Passage) -> Bool {
        stop.entry == passage.entry && stop.passage.range.location < passage.location + passage.length && passage.location < stop.passage.range.end
    }

    /// Share of the question's required groups found in the thread, by entry
    /// or by shown quote, leaving out the seed's own group.
    static func groupCoverage(_ q: BenchmarkKey.Question, _ thread: ThoughtThread, quotes: Bool, excluding: String?) -> Double {
        let groups = q.requiredGroups.subtracting(excluding.map { [$0] } ?? [])
        guard !groups.isEmpty else { return 1 }
        let covered = groups.filter { group in
            q.evidence.contains { passage in
                passage.group == group && thread.stops.contains { quotes ? overlaps($0, passage) : $0.entry == passage.entry }
            }
        }
        return Double(covered.count) / Double(groups.count)
    }

    /// The index passage holding the key's anchor passage (Connect) or earliest required passage.
    static func seedPassage(for q: BenchmarkKey.Question, entries: [String: IndexableEntry]) -> (Citation, String)? {
        let anchor = q.evidence.first { $0.group == "anchor" }
            ?? q.evidence.filter(\.isRequired).min { entries[$0.entry]!.recordedAt < entries[$1.entry]!.recordedAt }
        guard let anchor, let entry = entries[anchor.entry] else { return nil }
        let passage = PassageChunker.passages(entry: entry.id, transcript: entry.transcript, timings: entry.timings, maxWords: 40)
            .first { $0.range.location <= anchor.location && anchor.location < $0.range.end }
        return passage.flatMap { Citation(passage: $0, in: entry) }.map { ($0, anchor.group) }
    }

    /// A key event date as the period it names: a year, a month or a day.
    static func keyPeriod(_ text: String) -> DateInterval {
        let start = MemoryBenchmark.eventDate(text)!
        let unit: Calendar.Component = text.count == 4 ? .year : text.count == 7 ? .month : .day
        return DateInterval(start: start, end: utc.date(byAdding: unit, value: 1, to: start)!)
    }

    static func kindName(_ kind: ThreadLink.Kind) -> String {
        switch kind {
        case .matchesSeed: "matches question"
        case .sharedWords: "shared words"
        case .sharedName: "shared name"
        case .similarMeaning: "similar meaning"
        case .samePeriod: "same period"
        case .userMade: "made by the person"
        }
    }

    static func day(_ date: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func period(_ interval: DateInterval) -> String {
        let c = utc.dateComponents([.year, .month], from: interval.start)
        let months = utc.dateComponents([.month], from: interval.start, to: interval.end).month!
        return months == 12 ? "\(c.year!)" : months == 1 ? String(format: "%04d-%02d", c.year!, c.month!) : String(format: "%04d-%02d +%d months", c.year!, c.month!, months)
    }

    static func describe(_ link: ThreadLink) -> String {
        let from = link.sources.map { "\($0.passage) (\(day($0.recordedAt)))" }.joined(separator: ", ")
        let origin = link.isUserMade ? "made by the person" : "inferred"
        let score = link.score.map { String(format: ", %.2f", $0) } ?? ""
        switch link.kind {
        case .matchesSeed: return "matches the question (\(origin))"
        case .sharedWords(let words): return "shared words \"\(words.prefix(3).joined(separator: "\", \""))\" with \(from) (\(origin))"
        case .sharedName(let name): return "name \"\(name)\" also in \(from) (\(origin))"
        case .similarMeaning: return "similar meaning to \(from)\(score) (\(origin))"
        case .samePeriod(let p): return "recorded in \(period(p)), which \(from) talks about (\(origin))"
        case .userMade: return "linked from \(from) (\(origin))"
        }
    }

    static func render(_ thread: ThoughtThread, with builder: ThreadBuilder, title: String, key: BenchmarkKey.Question?) -> String {
        var text = "\n### \(title)\n\n"
        if !thread.notes.isEmpty { text += "Notes: \(thread.notes.map { "\($0)" }.joined(separator: "; "))\n\n" }
        for stop in thread.stops {
            let audio = stop.audioStart.map { String(format: "%.1f–%.1f s", $0, stop.audioEnd ?? $0) } ?? "no timings"
            let event = stop.eventDates.isEmpty ? "" : " · about \(stop.eventDates.map(period).joined(separator: ", "))"
            var mark = ""
            if let key {
                mark = key.evidence.contains { overlaps(stop, $0) } ? " ✓ key passage" : key.relevantEntries.contains(stop.entry) ? " ~ key entry, other passage" : key.decoys.contains { $0.entry == stop.entry } ? " ✗ decoy" : " · not in key"
            }
            // Words come from the resolver at the moment they're shown.
            let quote: String
            if case .current(let words, _, _, _, _) = builder.words(of: stop) { quote = words } else { quote = "(no longer matches the transcript; not shown)" }
            text += "- **\(day(stop.recordedAt))\(event)** `\(stop.passage.id)` audio \(audio)\(mark)\n  > \(quote)\n  \n  Why: \(stop.links.map(describe).joined(separator: "; "))\n"
        }
        return text
    }

    /// Event dates read from every entry, compared with the key's entry notes.
    static func eventDateReport(entries: [IndexableEntry], key: BenchmarkKey) -> String {
        var found = 0, right = 0
        var missed: [String] = [], extra: [String] = []
        let notes = Dictionary(uniqueKeysWithValues: key.entries.map { ($0.entry, $0) })
        for entry in entries {
            let read = EventDates.read(in: entry.transcript, recordedAt: entry.recordedAt, calendar: utc)
            let expected = notes[entry.id]?.eventDates ?? []
            for note in expected {
                if read.contains(where: { $0.intersects(keyPeriod(note.date)) }) { right += 1 } else { missed.append("\(entry.id) (\(note.date), \(note.what))") }
            }
            for period in read where !expected.contains(where: { period.intersects(keyPeriod($0.date)) }) {
                extra.append("\(entry.id) (\(Self.period(period)))")
            }
            found += read.count
        }
        let total = key.entries.reduce(0) { $0 + $1.eventDates.count }
        return "\n## Event dates read from the transcripts\n\nRead \(found) event dates in \(entries.count) entries. Key notes: \(total); matched \(right). Missed: \(missed.joined(separator: "; ")). Read but not in the key: \(extra.isEmpty ? "none" : extra.joined(separator: "; ")).\n"
    }
}
