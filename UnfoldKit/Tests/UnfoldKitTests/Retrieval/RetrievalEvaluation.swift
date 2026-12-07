import Foundation
import NaturalLanguage
import SQLite3
import Testing
@testable import UnfoldKit

/// Measures the retrieval prototype on the #49 benchmark and on a large
/// synthetic journal (issue #50). Opt-in, because it needs Apple's contextual
/// embedding assets and takes minutes:
///
///     UNFOLD_RETRIEVAL_EVAL=1 swift test --filter RetrievalEvaluation
///
/// UNFOLD_RETRIEVAL_SCALE=1 also builds a five-year journal of 3,650 entries.
/// UNFOLD_RETRIEVAL_REPORT=path adds the report to that file; every report is
/// also attached to the test results, which is how an iPhone run returns it
/// (docs/research/iphone-validation.md). Results are in
/// `docs/research/retrieval.md`.
@Suite("Retrieval evaluation", .serialized, .enabled(if: ProcessInfo.processInfo.environment["UNFOLD_RETRIEVAL_EVAL"] != nil))
struct RetrievalEvaluation {
    static let chunkSizes = [20, 40, 60, Int.max]

    /// `stored`: the variant needs an index with one vector per passage.
    static let variants: [(name: String, stored: Bool, options: SearchOptions)] = [
        ("Keyword", false, SearchOptions(rerank: false, dates: false)),
        ("Keyword + dates", false, SearchOptions(rerank: false, dates: true)),
        ("Keyword + re-rank 30", false, SearchOptions(rerank: true, dates: false, rerankDepth: 30)),
        ("Keyword + re-rank 30 + dates", false, SearchOptions(rerank: true, dates: true, rerankDepth: 30)),
        ("Keyword + re-rank 50 + dates", false, SearchOptions(rerank: true, dates: true, rerankDepth: 50)),
        ("Vectors", true, SearchOptions(keyword: false, vectors: true, rerank: false, dates: false)),
        ("Keyword + vectors + dates", true, SearchOptions(vectors: true, rerank: false, dates: true)),
        ("Keyword + vectors + re-rank 30 + dates", true, SearchOptions(vectors: true, rerank: true, dates: true, rerankDepth: 30)),
        // Upper bound: late interaction over every passage. Impractical (see the report).
        ("Keyword + late interaction on all + dates", false, SearchOptions(rerank: true, dates: true, rerankDepth: .max)),
    ]

    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    @Test("Relevance, speed, memory and size on the benchmark journal")
    func benchmark() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let embedder = try #require(ContextualEmbedder(), "Apple's contextual embedding assets aren't on this Mac")
        let entries = journal.entries.map {
            IndexableEntry(id: $0.id, recordedAt: MemoryBenchmark.recordedDate($0.recordedAt)!, transcript: $0.transcript, timings: [])
        }
        let textBytes = journal.entries.reduce(0) { $0 + $1.transcript.utf8.count }
        let clock = ContinuousClock()
        let f = BenchmarkRunTests.f
        let ms = BenchmarkRunTests.ms

        var report = """
        # Retrieval evaluation (#50)

        Device: \(DeviceStatus.summary()).
        Journal version \(journal.version), answer key version \(key.version): \(journal.entries.count) entries, \(key.questions.count) questions, \(textBytes) bytes of transcript text.
        Embedding: NLContextualEmbedding \(embedder.identifier), \(embedder.model.dimension) dimensions, reads up to \(embedder.maximumTokens) tokens.
        Keyword: SQLite \(String(cString: sqlite3_libversion())) FTS5, BM25, Porter stemming. Fusion: reciprocal rank, k = 60, up to 50 passages per ranking.
        Targets (fixed in evaluation.md): Recall@5 ≥ 0.80, Recall@10 ≥ 0.90, Precision@R ≥ 0.60, time coverage ≥ 0.80, contradiction coverage ≥ 0.80, decoy rate ≤ 0.20.
        Passage@5: share of needed evidence groups where the best passage of one of the top 5 entries overlaps the key's passage.
        Decoys (answerable): decoy rate over answerable questions only; on missing-answer questions any decoy in the top 5 counts.

        | Passage size | System | Recall@5 | Recall@10 | Precision@R | Time cov. | Contra. cov. | Decoy rate | Decoys (answerable) | Passage@5 | Connect R@5 | Abstained (missing / answerable) | Search median / p95 ms |
        | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |

        """
        var resources = "\n| Passage size | Index | Passages | Build | File size | Memory change (build + all searches) |\n| --- | --- | --- | --- | --- | --- |\n"
        var details = ""

        for size in Self.chunkSizes {
            let label = size == .max ? "whole entry" : "\(size) words"
            for stored in [false, true] {
                let url = try RetrievalIndexTests.temporaryFile()
                let memoryBefore = BenchmarkRunTests.memoryFootprint()
                let start = clock.now
                let index = try RetrievalIndex(url: url, maxWords: size, embedder: stored ? embedder : nil)
                let sync = try index.sync(entries)
                let built = clock.now - start
                #expect(sync.embeddingFailures == 0)

                for variant in Self.variants where variant.stored == stored {
                    if variant.options.rerankDepth == .max, size != 40 { continue }
                    var run: RetrievalScores.Run = [:]
                    var hits: [String: [EntryHit]] = [:]
                    var times: [Duration] = []
                    _ = try index.search(key.questions[0].question, options: variant.options, reranker: embedder, now: DateScopeTests.now, calendar: Self.utc)
                    for question in key.questions {
                        let t = clock.now
                        let found = try index.search(question.question, options: variant.options, reranker: embedder, now: DateScopeTests.now, calendar: Self.utc)
                        times.append(clock.now - t)
                        hits[question.id] = found
                        run[question.id] = found.map(\.entry)
                    }
                    let s = RetrievalScores(key: key, run: run)
                    let answerableDecoys = key.questions.filter { !$0.decoys.isEmpty && $0.expect != .abstain }
                    let decoysAnswerable = RetrievalScores.mean(answerableDecoys.map { RetrievalScores.decoyFirst(in: $0, ranked: run[$0.id] ?? []) ? 1 : 0 })
                    report += "| \(label) | \(variant.name) | \(f(s.recallAt5)) | \(f(s.recallAt10)) | \(f(s.precisionAtR)) | \(f(s.timeCoverage)) | \(f(s.contradictionCoverage)) | \(f(s.decoyRate)) | \(f(decoysAnswerable)) | \(f(Self.passageRecall(key: key, hits: hits))) | \(f(s.recallAt5ByMode[.connect] ?? 0)) | \(s.abstained) / \(s.falseAbstentions) | \(ms(BenchmarkRunTests.median(times))) / \(ms(BenchmarkRunTests.percentile(times, 0.95))) |\n"
                    if size == 40, variant.name == "Keyword + re-rank 30 + dates" {
                        details += "\n" + BenchmarkRunTests.report(system: "\(variant.name), \(label) passages", journal: journal, key: key, scores: s)
                    }
                }
                let memoryAfter = BenchmarkRunTests.memoryFootprint()
                resources += "| \(label) | \(stored ? "keyword + stored vectors" : "keyword only") | \(try index.count("passages")) | \(ms(built)) ms | \(index.fileSize / 1024) KB (\(String(format: "%.1f", Double(index.fileSize) / Double(textBytes)))x text) | \((memoryAfter - memoryBefore) / 1024) KB |\n"
            }
        }

        let output = report + resources + details
        print(output)
        try Self.save(output)
    }

    /// Questions naming a period, on the benchmark journal, with the entry
    /// that answers each. "event": the period is when something happened,
    /// which may differ from when it was recorded.
    static let dateQuestions: [(question: String, relevant: Set<String>, kind: String)] = [
        ("What was going on at work in spring 2023?", ["m032", "m034", "m035", "m036"], "recording"),
        ("What did I say about Halberd in 2022?", ["m017"], "recording"),
        ("How did I describe Halberd in 2025?", ["m084"], "recording"),
        ("What was I worried about in November 2022?", ["m023"], "recording"),
        ("What happened with the workshop in August 2025?", ["m091"], "recording"),
        ("Did I think freelancing was a good idea in January 2022?", ["m001"], "recording"),
        ("What did I say about the waiting list this year?", ["m109"], "recording, relative"),
        ("How did I feel about going into Elsden last month?", ["m116"], "recording, relative"),
        ("What did I say about running two years ago?", ["m053"], "recording, relative"),
        ("How did I feel the week Nan died in February 2023?", ["m030"], "event, recorded in period"),
        ("When did I tell Brennan I was leaving, in December 2025?", ["m098"], "event, recorded in period"),
        ("What did Nell and I row about at Nan's funeral in February 2023?", ["m100"], "event, recorded 2026"),
        ("Did Nell and I fall out in 2023?", ["m100"], "event, recorded 2026"),
        ("What happened to my wrist in summer 2019?", ["m067"], "event, no recordings then"),
        ("What was my first day at Halberd like in January 2018?", ["m003"], "event, no recordings then"),
    ]

    @Test("Date policies: benchmark scores and what a named period does to the right entry's rank")
    func datePolicies() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let reranker = ContextualEmbedder()
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(journal.entries.map {
            IndexableEntry(id: $0.id, recordedAt: MemoryBenchmark.recordedDate($0.recordedAt)!, transcript: $0.transcript, timings: [])
        })
        let now = DateScopeTests.now
        let f = BenchmarkRunTests.f
        let policies: [(String, SearchOptions)] = [("Dates off", SearchOptions(dates: false))]
            + DatePolicy.allCases.map { ($0.rawValue, SearchOptions(dates: true, datePolicy: $0)) }
        var report = "\n## Date policies\n\nKeyword + re-rank 30, 40-word passages\(reranker == nil ? " (re-ranking unavailable: keyword only)" : ""); today fixed at 6 December 2026.\n\n"
        report += "| Policy | Recall@5 | Recall@10 | Precision@R | Time cov. | Decoy rate |\n| --- | --- | --- | --- | --- | --- |\n"
        for (name, options) in policies {
            var run: RetrievalScores.Run = [:]
            for question in key.questions {
                run[question.id] = try index.search(question.question, options: options, reranker: reranker, now: now, calendar: Self.utc).map(\.entry)
            }
            let s = RetrievalScores(key: key, run: run)
            report += "| \(name) | \(f(s.recallAt5)) | \(f(s.recallAt10)) | \(f(s.precisionAtR)) | \(f(s.timeCoverage)) | \(f(s.decoyRate)) |\n"
        }

        report += "\nRank of the answering entry in the top 10 (– means not in the top 10):\n\n| Question | Kind | Period read | " + policies.map(\.0).joined(separator: " | ") + " |\n| --- | --- | --- |" + String(repeating: " --- |", count: policies.count) + "\n"
        var worse = [String: Int](), better = [String: Int](), lost = [String: Int]()
        for item in Self.dateQuestions {
            var ranks: [Int?] = []
            for (_, options) in policies {
                let found = try index.search(item.question, options: options, reranker: reranker, now: now, calendar: Self.utc).map(\.entry)
                ranks.append(found.firstIndex(where: item.relevant.contains).map { $0 + 1 })
            }
            for (offset, (name, _)) in policies.enumerated().dropFirst() {
                let off = ranks[0] ?? 99, on = ranks[offset] ?? 99
                if on > off { worse[name, default: 0] += 1 }
                if on < off { better[name, default: 0] += 1 }
                if ranks[0] != nil, ranks[offset] == nil { lost[name, default: 0] += 1 }
            }
            let periods = try index.namedPeriods(in: item.question, now: now, calendar: Self.utc).map(\.phrase).joined(separator: "; ")
            report += "| \(item.question) | \(item.kind) | \(periods.isEmpty ? "none applied" : periods) | " + ranks.map { $0.map(String.init) ?? "–" }.joined(separator: " | ") + " |\n"
        }
        report += "\n" + policies.dropFirst().map { "- \($0.0): \(better[$0.0] ?? 0) better, \(worse[$0.0] ?? 0) worse, \(lost[$0.0] ?? 0) pushed out of the top 10, of \(Self.dateQuestions.count) questions." }.joined(separator: "\n") + "\n"
        print(report)
        try Self.save(report)
    }

    @Test("Current and proposed (not adopted) search measures, for evaluation.md")
    func proposedMeasures() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let reranker = try #require(ContextualEmbedder(), "Apple's contextual embedding assets aren't on this Mac")
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(journal.entries.map {
            IndexableEntry(id: $0.id, recordedAt: MemoryBenchmark.recordedDate($0.recordedAt)!, transcript: $0.transcript, timings: [])
        })
        let baseline = KeywordBaseline(entries: journal.entries)
        var runs: [(String, RetrievalScores.Run)] = [("Keyword baseline (#49)", [:]), ("Recommended", [:])]
        for question in key.questions {
            runs[0].1[question.id] = baseline.search(question.question)
            runs[1].1[question.id] = try index.search(question.question, reranker: reranker, now: DateScopeTests.now, calendar: Self.utc).map(\.entry)
        }
        // Trace questions whose evidence repeats the question's own key word ("running", "kids").
        let wordRepeating: Set<String> = ["trace-03", "trace-04"]
        let f = BenchmarkRunTests.f
        var report = "\n## Current and proposed measures\n\n| System | Decoy rate (current) | Decoy rate, answerable only (proposed) | Time coverage (current) | Time coverage without trace-03 and trace-04 | Passage@5 |\n| --- | --- | --- | --- | --- | --- |\n"
        for (name, run) in runs {
            let s = RetrievalScores(key: key, run: run)
            let answerable = key.questions.filter { !$0.decoys.isEmpty && $0.expect != .abstain }
            let decoys = RetrievalScores.mean(answerable.map { RetrievalScores.decoyFirst(in: $0, ranked: run[$0.id] ?? []) ? 1 : 0 })
            let trace = key.questions.filter { $0.mode == .trace && $0.expect != .abstain && !wordRepeating.contains($0.id) }
            let time = RetrievalScores.mean(trace.map { RetrievalScores.recall(of: $0, in: run[$0.id] ?? [], top: 10) })
            var hits: [String: [EntryHit]] = [:]
            if name == "Recommended" {
                for question in key.questions { hits[question.id] = try index.search(question.question, reranker: reranker, now: DateScopeTests.now, calendar: Self.utc) }
            }
            report += "| \(name) | \(f(s.decoyRate)) | \(f(decoys)) | \(f(s.timeCoverage)) | \(f(time)) | \(hits.isEmpty ? "–" : f(Self.passageRecall(key: key, hits: hits))) |\n"
        }
        print(report)
        try Self.save(report)
    }

    /// Adds a report to UNFOLD_RETRIEVAL_REPORT (on the Mac) and attaches it
    /// to the test results, which is how it comes back from an iPhone.
    static func save(_ text: String) throws {
        Attachment.record(text, named: "retrieval-report.md")
        guard let path = ProcessInfo.processInfo.environment["UNFOLD_RETRIEVAL_REPORT"] else { return }
        let existing = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        try (existing + text).write(toFile: path, atomically: true, encoding: .utf8)
    }

    /// Share of needed evidence groups whose key passage overlaps the best
    /// passage shown for one of the top five entries: what a first screen
    /// of results with one quote each would show.
    static func passageRecall(key: BenchmarkKey, hits: [String: [EntryHit]]) -> Double {
        let answerable = key.questions.filter { $0.expect != .abstain }
        return RetrievalScores.mean(answerable.map { question in
            let shown = (hits[question.id] ?? []).prefix(5).compactMap(\.passages.first)
            let groups = question.requiredGroups
            let covered = groups.filter { group in
                question.evidence.contains { passage in
                    passage.group == group && shown.contains {
                        $0.entry == passage.entry && $0.range.location < passage.location + passage.length && passage.location < $0.range.end
                    }
                }
            }
            return Double(covered.count) / Double(groups.count)
        })
    }

    @Test("First use on this device: embedding assets, keyword fallback, and the index file in Caches")
    func firstUse() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let clock = ContinuousClock()
        let model = NLContextualEmbedding(language: .english)
        // Read once, so the report and the branch below agree.
        let assetsPresent = model?.hasAvailableAssets ?? false
        var report = "\n## First use on this device\n\n- Device: \(DeviceStatus.summary()).\n"
        report += "- Contextual embedding (English): \(model.map { "model \($0.modelIdentifier), assets present \(assetsPresent)" } ?? "not offered on this system").\n"

        // Without the model, search must still work: keyword and dates only.
        let caches = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("UnfoldRetrievalCheck-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        var url = caches.appendingPathComponent("Search.sqlite")
        let index = try RetrievalIndex(url: url, embedder: nil)
        report += "- SQLite \(String(cString: sqlite3_libversion())); FTS5 secure-delete \(index.ftsSecureDelete ? "on" : "unavailable, so the scrub alone removes deleted words").\n"
        try index.sync(journal.entries.map {
            IndexableEntry(id: $0.id, recordedAt: MemoryBenchmark.recordedDate($0.recordedAt)!, transcript: $0.transcript, timings: [])
        })
        var run: RetrievalScores.Run = [:]
        let start = clock.now
        for question in key.questions {
            run[question.id] = try index.search(question.question, options: SearchOptions(rerank: false), reranker: nil, now: DateScopeTests.now, calendar: Self.utc).map(\.entry)
        }
        let scores = RetrievalScores(key: key, run: run)
        report += "- Keyword + dates without the model: Recall@5 \(BenchmarkRunTests.f(scores.recallAt5)), \(BenchmarkRunTests.ms((clock.now - start) / key.questions.count)) ms per search.\n"
        #expect(scores.recallAt5 > 0)

        // With the assets present, load and use the model now (in Airplane Mode
        // on the second run), and say what failed rather than stopping.
        if let model, assetsPresent {
            report += "- Assets were already on this device, so the case of assets missing while offline can't be reproduced here.\n"
            let loadStart = clock.now
            do {
                try model.load()
                let loaded = clock.now - loadStart
                let embedder = try #require(ContextualEmbedder(), "The model loaded but the embedder couldn't be made")
                let passage = try #require(index.allPassages(of: journal.entries[0].id).first)
                let text = try #require(QuoteLocator(journal.entries[0].transcript).substring(passage.range))
                let vectorStart = clock.now
                let vector = try embedder.vector(for: text)
                let embedded = clock.now - vectorStart
                let question = key.questions[0].question
                let searchStart = clock.now
                let reranked = try index.search(question, reranker: embedder, now: DateScopeTests.now, calendar: Self.utc)
                report += "- Model loaded in \(BenchmarkRunTests.ms(loaded)) ms; one passage embedded in \(BenchmarkRunTests.ms(embedded)) ms (\(vector.count) dimensions); one re-ranked search in \(BenchmarkRunTests.ms(clock.now - searchStart)) ms, \(reranked.count) results.\n"
            } catch {
                report += "- Using the model failed after \(BenchmarkRunTests.ms(clock.now - loadStart)) ms: \(error.localizedDescription).\n"
            }
        } else {
            report += "- Assets missing: search used keywords and dates only, as above.\n"
        }

        // What iOS reports for the index file where the design puts it (#59).
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
        url.removeAllCachedResourceValues()
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let excluded = try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
        report += "- Index file in Caches: protection \((attributes[.protectionKey] as? FileProtectionType)?.rawValue ?? "none reported"), excluded from backup after setting it: \(excluded.map(String.init) ?? "unknown"). On iOS, Caches is never backed up, whatever this flag says.\n"
        print(report)
        try Self.save(report)
    }

    @Test(
        "Build, search, update and delete costs for a five-year journal",
        .enabled(if: ProcessInfo.processInfo.environment["UNFOLD_RETRIEVAL_SCALE"] != nil)
    )
    func scale() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let memoryAtStart = BenchmarkRunTests.memoryFootprint()
        let embedder = try #require(ContextualEmbedder(), "Apple's contextual embedding assets aren't on this Mac")
        let memoryWithModel = BenchmarkRunTests.memoryFootprint()
        let entries = Self.syntheticJournal(from: journal, count: 3_650, wordsPerEntry: 250)
        let words = entries.reduce(0) { $0 + QuoteLocator.wordCount($1.transcript) }
        let textBytes = entries.reduce(0) { $0 + $1.transcript.utf8.count }
        let clock = ContinuousClock()
        let ms = BenchmarkRunTests.ms
        var report = "\n## Five-year synthetic journal\n\n\(entries.count) entries (two a day for five years), \(words) words, \(textBytes / 1024) KB of text. Sentences are remixed from the benchmark journal, so relevance isn't scored here. 40-word passages.\n\n"
        report += "- Device: \(DeviceStatus.summary()).\n"
        report += "- Loading the embedding model added \((memoryWithModel - memoryAtStart) / 1_048_576) MB to the app's memory.\n"

        // The recommended index: keyword only, nothing embedded at index time.
        let url = try RetrievalIndexTests.temporaryFile()
        var start = clock.now
        let index = try RetrievalIndex(url: url, maxWords: 40, embedder: nil)
        try index.sync(entries)
        let passages = try index.count("passages")
        report += "- Keyword index: \(passages) passages, built in \(Self.seconds(clock.now - start)), \(index.fileSize / 1024) KB on disk (\(String(format: "%.1f", Double(index.fileSize) / Double(textBytes)))x the text).\n"
        start = clock.now
        let inMemory = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try inMemory.sync(entries)
        report += "- The same index kept in memory only (rebuilt at each launch, nothing stored): \(Self.seconds(clock.now - start)).\n"

        for depth in [30, 50] {
            let options = SearchOptions(rerank: true, dates: true, rerankDepth: depth)
            let before = BenchmarkRunTests.memoryFootprint()
            var times: [Duration] = []
            for question in key.questions {
                let t = clock.now
                _ = try index.search(question.question, options: options, reranker: embedder, now: DateScopeTests.now, calendar: Self.utc)
                times.append(clock.now - t)
            }
            let after = BenchmarkRunTests.memoryFootprint()
            report += "- Keyword + re-rank \(depth) + dates: \(ms(BenchmarkRunTests.median(times))) ms median, \(ms(BenchmarkRunTests.percentile(times, 0.95))) ms p95 over \(times.count) searches; memory changed \((after - before) / 1024) KB.\n"
        }
        var keywordTimes: [Duration] = []
        for question in key.questions {
            let t = clock.now
            _ = try index.search(question.question, options: SearchOptions(rerank: false), now: DateScopeTests.now, calendar: Self.utc)
            keywordTimes.append(clock.now - t)
        }
        report += "- Keyword + dates alone (the fallback without the embedding model): \(ms(BenchmarkRunTests.median(keywordTimes))) ms median, \(ms(BenchmarkRunTests.percentile(keywordTimes, 0.95))) ms p95.\n"

        start = clock.now
        let unchanged = try index.sync(entries)
        report += "- Sync with nothing changed (fingerprints every transcript): \(Self.seconds(clock.now - start)) (\(unchanged.unchanged) unchanged).\n"
        var changed = entries
        let edited = entries[100].transcript + " I changed my mind about the varnish."
        changed[100] = IndexableEntry(id: entries[100].id, recordedAt: entries[100].recordedAt, transcript: edited, timings: [])
        start = clock.now
        let update = try index.sync(changed)
        report += "- One re-transcribed entry re-indexed: \(Self.seconds(clock.now - start)) (\(update.updated) updated).\n"
        start = clock.now
        try index.delete(entry: entries[200].id)
        report += "- Deleting one entry, including the merge that removes its words from the file: \(Self.seconds(clock.now - start)).\n"
        start = clock.now
        let next = IndexableEntry(id: "new", recordedAt: .now, transcript: entries[300].transcript, timings: [])
        try index.sync(changed.filter { $0.id != entries[200].id } + [next])
        report += "- Adding one new entry: \(Self.seconds(clock.now - start)).\n"
        report += "- Index file after these changes: \(index.fileSize / 1024) KB.\n"

        // For comparison: storing one vector per passage, measured on the first year.
        let year = Array(entries.prefix(730))
        let vectorURL = try RetrievalIndexTests.temporaryFile()
        start = clock.now
        let vectorIndex = try RetrievalIndex(url: vectorURL, maxWords: 40, embedder: embedder)
        try vectorIndex.sync(year)
        let built = clock.now - start
        let yearPassages = try vectorIndex.count("passages")
        report += "- Stored vectors, for comparison (first year, \(year.count) entries, \(yearPassages) passages): embedded and indexed in \(Self.seconds(built)) (\(ms(built / yearPassages)) ms per passage), \(vectorIndex.fileSize / 1024) KB on disk. Five years would take about \(Self.seconds(built * 5)) and \(vectorIndex.fileSize * 5 / 1_048_576) MB.\n"

        report += "- Peak memory footprint of the test process during the whole run: \(DeviceStatus.peakFootprint() / 1_048_576) MB.\n"
        report += "- Device after the run: \(DeviceStatus.summary()).\n"
        print(report)
        try Self.save(report)
    }

    /// Fictional entries made of the benchmark's own sentences in a seeded
    /// shuffle, two a day from 2022, about `wordsPerEntry` words each.
    static func syntheticJournal(from journal: BenchmarkJournal, count: Int, wordsPerEntry: Int) -> [IndexableEntry] {
        let sentences = journal.entries.flatMap { entry in
            Sectioning.sentenceRanges(in: entry.transcript).compactMap { QuoteLocator(entry.transcript).substring($0) }
        }
        var seed: UInt64 = 49
        func next() -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int(seed >> 33)
        }
        let first = MemoryBenchmark.recordedDate("2022-01-01T08:00:00")!
        return (0..<count).map { index in
            var text: [String] = []
            var words = 0
            while words < wordsPerEntry {
                let sentence = sentences[next() % sentences.count]
                text.append(sentence)
                words += QuoteLocator.wordCount(sentence)
            }
            return IndexableEntry(
                id: String(format: "s%05d", index),
                recordedAt: first.addingTimeInterval(Double(index) * 43_200),
                transcript: text.joined(separator: " "),
                timings: []
            )
        }
    }

    static func seconds(_ duration: Duration) -> String {
        String(format: "%.2f s", Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18)
    }
}
