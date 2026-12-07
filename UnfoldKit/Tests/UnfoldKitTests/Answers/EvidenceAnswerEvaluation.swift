import Foundation
import FoundationModels
import Testing
@testable import UnfoldKit

/// Measures the answer prototype on the #49 benchmark with Apple's on-device
/// model (issue #52). Opt-in, because it needs Apple Intelligence on this Mac
/// and takes several minutes:
///
///     UNFOLD_ANSWER_EVAL=1 UNFOLD_ANSWER_REPORT=/tmp/answers.md swift test --filter EvidenceAnswerEvaluation
///
/// Compares search results alone (the fallback), quotes only, and quotes with
/// a labeled AI sentence. Results and the claim-support review are in
/// `docs/research/answers.md`.
///
/// It prints full quotes and raw AI sentences to the console and the report.
/// That's acceptable only for the fictional benchmark; app code must never
/// log or keep journal words or AI text.
@Suite("Evidence answer evaluation", .serialized, .enabled(if: ProcessInfo.processInfo.environment["UNFOLD_ANSWER_EVAL"] == "1"))
struct EvidenceAnswerEvaluation {
    struct Row {
        let question: BenchmarkKey.Question
        let search: JournalAnswer
        let quotes: JournalAnswer
        let sentence: JournalAnswer
        /// The on-device second opinion on the raw sentence: supported, and how long it took.
        let judge: (supported: Bool, seconds: Double)?
        let judgeError: String?
    }

    @Test("Answers on the benchmark journal: citations, abstention, sentences, latency, memory", .timeLimit(.minutes(60)))
    func benchmark() async throws {
        let (journal, key) = try MemoryBenchmark.load()
        let generator = OnDeviceAnswerGenerator()
        try #require(generator.availability() == .available, "Apple's on-device model isn't available on this Mac")
        let reranker = ContextualEmbedder()
        let calendar = RetrievalEvaluation.utc

        // Fictional audio positions: half a second per word, so quotes carry a time to play from.
        let entries = journal.entries.map { entry in
            IndexableEntry(id: entry.id, recordedAt: MemoryBenchmark.recordedDate(entry.recordedAt)!, transcript: entry.transcript, timings: evenlyTimed(entry.transcript).words)
        }
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        let lookup = { (id: String) in byID[id] }
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(entries)
        let answerer = EvidenceAnswerer(index: index, reranker: reranker, generator: generator, calendar: calendar, now: DateScopeTests.now, lookup: lookup)
        let searchOnly = EvidenceAnswerer(index: index, reranker: reranker, generator: nil, calendar: calendar, now: DateScopeTests.now, lookup: lookup)
        if reranker == nil { searchOnly.searchOptions.rerank = false; answerer.searchOptions.rerank = false }
        // UNFOLD_ANSWER_ENTRIES=8 widens the context beyond #50's recommended five entries.
        if let wider = ProcessInfo.processInfo.environment["UNFOLD_ANSWER_ENTRIES"].flatMap(Int.init) {
            answerer.limits.entries = wider
            searchOnly.limits.entries = wider
        }

        let footprintStart = BenchmarkRunTests.memoryFootprint()
        var inferenceRSS = [Self.inferenceServiceMB()]
        var rows: [Row] = []
        // UNFOLD_ANSWER_ONLY=ask-01,abs-02 runs a few questions while iterating.
        let only = ProcessInfo.processInfo.environment["UNFOLD_ANSWER_ONLY"].map { Set($0.split(separator: ",").map(String.init)) }
        for question in key.questions where only?.contains(question.id) ?? true {
            let search = await searchOnly.answer(question.question, style: .quotesOnly)
            let quotes = await answerer.answer(question.question, style: .quotesOnly)
            let sentence = await answerer.answer(question.question, style: .quotesAndSentence)
            var judge: (Bool, Double)?
            var judgeError: String?
            if sentence.outcome == .quoted, let raw = sentence.diagnostics.rawSentence {
                do { judge = try await generator.judge(sentence: raw, quotes: answerer.shownWords(sentence.citations), calendar: calendar) } catch { judgeError = String(describing: error) }
            }
            rows.append(Row(question: question, search: search, quotes: quotes, sentence: sentence, judge: judge, judgeError: judgeError))
            inferenceRSS.append(Self.inferenceServiceMB())
            print("\(question.id): search \(search.outcome), quotes \(quotes.outcome) \(quotes.citations.count), sentence \(sentence.outcome) \(sentence.diagnostics.rawSentence ?? "-")")
        }
        let footprintEnd = BenchmarkRunTests.memoryFootprint()

        // Deliberately too much context (every passage of every entry, about 11,000 tokens): what an overflow does.
        let overflowHits = try entries.map { EntryHit(entry: $0.id, passages: try index.allPassages(of: $0.id)) }
        let overflowContext = await ContextPacker.pack(
            question: "How did my feelings about work, home, running and my family change?", hits: overflowHits, lookup: lookup,
            overheadTokens: await generator.overheadTokens(for: .quotesOnly),
            limits: PackingLimits(contextTokens: 100_000, replyTokens: 600, entries: entries.count, passagesPerEntry: 50), calendar: calendar,
            count: { await generator.tokenCount($0) }
        )
        var overflowResult = "answered without error"
        do { _ = try await generator.generate(overflowContext, style: .quotesOnly) } catch {
            overflowResult = "\(error) → fallback reason \(EvidenceAnswerer.reason(for: error))"
        }

        var report = Self.report(rows: rows, journal: journal, key: key, reranker: reranker, model: generator.model, show: answerer.show)
        report += "\n## Resources\n\n"
        report += "- Unfold's process footprint: \(footprintStart / 1_048_576) MB before the questions, \(footprintEnd / 1_048_576) MB after (the model runs in a system process, not Unfold's).\n"
        let rss = inferenceRSS.compactMap { $0 }
        if let low = rss.min(), let high = rss.max() { report += "- On-device inference service resident memory: \(low) to \(high) MB across the run (sampled after each question).\n" }
        report += "- Overflow probe: \(overflowContext.promptTokens) tokens from \(overflowContext.passages.count) passages against a \(generator.model.contextSize)-token context: \(overflowResult).\n"
        report += Self.details(rows: rows, calendar: calendar, show: answerer.show)
        print(report)
        if let path = ProcessInfo.processInfo.environment["UNFOLD_ANSWER_REPORT"] {
            try report.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    // MARK: Scoring

    static func benchmarkAnswers(_ rows: [Row], show: (VerifiedQuote) -> VerifiedQuote.Shown?, _ pick: (Row) -> JournalAnswer) -> [BenchmarkAnswer] {
        rows.map { row in
            let answer = pick(row)
            return BenchmarkAnswer(
                question: row.question.id,
                abstained: answer.abstained,
                citations: answer.citations.map { .init(entry: $0.entry, location: $0.range.location, length: $0.range.length, quote: show($0)?.text) }
            )
        }
    }

    /// Share of the needed groups the model was shown, averaged over answerable questions.
    static func contextRecall(_ rows: [Row], mode: BenchmarkKey.Mode? = nil) -> Double {
        let values = rows.filter { $0.question.expect != .abstain && (mode == nil || $0.question.mode == mode) }.map { row in
            let groups = row.question.requiredGroups
            let packed = row.quotes.diagnostics.packed
            let covered = groups.filter { group in
                row.question.evidence.contains { evidence in
                    evidence.group == group && packed.contains { $0.entry == evidence.entry && $0.range.location < evidence.location + evidence.length && evidence.location < $0.range.end }
                }
            }
            return groups.isEmpty ? 0 : Double(covered.count) / Double(groups.count)
        }
        return RetrievalScores.mean(values)
    }

    static func coverage(_ rows: [Row], journal: BenchmarkJournal, key: BenchmarkKey, mode: BenchmarkKey.Mode, show: (VerifiedQuote) -> VerifiedQuote.Shown?, _ pick: (Row) -> JournalAnswer) -> Double {
        let subset = rows.filter { $0.question.mode == mode }
        let keySubset = BenchmarkKey(version: key.version, corpusVersion: key.corpusVersion, entries: key.entries, questions: subset.map(\.question))
        return AnswerScores(key: keySubset, journal: journal, answers: benchmarkAnswers(subset, show: show, pick)).evidenceCoverage
    }

    /// Retrospective questions: a quote states the event's year, or the sentence does.
    static func eventDateRows(_ rows: [Row]) -> [(row: Row, years: Set<String>)] {
        rows.compactMap { row in
            let years = Set(row.question.evidence.filter { $0.isRequired }.compactMap { $0.eventDate.map { String($0.prefix(4)) } })
            return years.isEmpty || row.question.expect == .abstain ? nil : (row, years)
        }
    }

    static func report(rows: [Row], journal: BenchmarkJournal, key: BenchmarkKey, reranker: ContextualEmbedder?, model: SystemLanguageModel, show: (VerifiedQuote) -> VerifiedQuote.Shown?) -> String {
        let f = BenchmarkRunTests.f
        let variants: [(String, (Row) -> JournalAnswer)] = [("Search results only (fallback)", \.search), ("Quotes only", \.quotes), ("Quotes + AI sentence", \.sentence)]
        var text = """
        # Evidence-backed answers evaluation (#52)

        Journal version \(journal.version), answer key version \(key.version), \(key.questions.count) questions. \
        Search: \(reranker.map { "keyword + re-rank 30 (\($0.identifier)) + dates" } ?? "keyword + dates (contextual embedding unavailable)"), 40-word passages. \
        Context: top \(ProcessInfo.processInfo.environment["UNFOLD_ANSWER_ENTRIES"] ?? "5") entries, up to 3 passages each, packed to a 4,096-token budget with 600 kept for the reply. \
        Model: SystemLanguageModel, context \(model.contextSize), greedy decoding.

        | Measure | Target | \(variants.map(\.0).joined(separator: " | ")) |
        | --- | --- | --- | --- | --- |

        """
        let scores = variants.map { AnswerScores(key: key, journal: journal, answers: benchmarkAnswers(rows, show: show, $0.1)) }
        func line(_ name: String, _ target: String, _ value: (AnswerScores) -> String) {
            text += "| \(name) | \(target) | \(scores.map(value).joined(separator: " | ")) |\n"
        }
        line("Citation validity", "100%") { "\(f($0.citationValidity * 100))% (\($0.validCitations)/\($0.citations))" }
        line("Citation accuracy", "≥ 0.90") { "\(f($0.citationAccuracy)) (\($0.accurateCitations)/\($0.validCitations))" }
        // Supplementary, not a target: the key's passages are short, so a quote from the right
        // entry next to the key's words counts as inaccurate above.
        let inKeyCells = variants.map { variant -> String in
            let cited = rows.flatMap { row in variant.1(row).citations.map { (row.question, $0) } }
            let inKey = cited.filter { $0.0.relevantEntries.contains($0.1.entry) }
            return "\(f(cited.isEmpty ? 0 : Double(inKey.count) / Double(cited.count))) (\(inKey.count)/\(cited.count))"
        }
        text += "| Citations from an entry in the key (supplementary) | – | \(inKeyCells.joined(separator: " | ")) |\n"
        line("Evidence coverage", "≥ 0.80") { f($0.evidenceCoverage) }
        line("Abstention (missing-answer)", "≥ 0.85") { f($0.abstentionRate) }
        line("False abstention", "≤ 0.10") { f($0.falseAbstentionRate) }
        line("Contradictions, both sides cited", "≥ 0.80") { f($0.contradictionsBothSides) }
        for mode in BenchmarkKey.Mode.allCases {
            text += "| Evidence coverage, \(mode.rawValue) | – | \(variants.map { f(coverage(rows, journal: journal, key: key, mode: mode, show: show, $0.1)) }.joined(separator: " | ")) |\n"
        }

        text += "\nContext recall (needed evidence groups the model was shown): \(f(contextRecall(rows))) overall; "
        text += BenchmarkKey.Mode.allCases.map { "\($0.rawValue) \(f(contextRecall(rows, mode: $0)))" }.joined(separator: ", ") + ".\n"

        // Outcomes and fallbacks.
        text += "\n## Outcomes\n\n| Variant | Quoted | Not found | Search results (why) |\n| --- | --- | --- | --- |\n"
        for (name, pick) in variants {
            let answers = rows.map(pick)
            var reasons: [String: Int] = [:]
            for answer in answers { if case .searchResults(let reason) = answer.outcome { reasons["\(reason)".components(separatedBy: "(").first!, default: 0] += 1 } }
            text += "| \(name) | \(answers.filter { $0.outcome == .quoted }.count) | \(answers.filter { $0.outcome == .notFound }.count) | \(reasons.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")) |\n"
        }

        // Citation handling.
        text += "\n## Citation handling\n\n| Variant | Quotes picked | Invented labels | Stale | Relabeled to the passage with those words | Widened to the whole passage |\n| --- | --- | --- | --- | --- | --- |\n"
        for (name, pick) in variants.dropFirst() {
            let d = rows.map { pick($0).diagnostics }
            text += "| \(name) | \(rows.map { pick($0).citations.count }.reduce(0, +)) shown | \(d.map(\.inventedLabels.count).reduce(0, +)) | \(d.map(\.rejectedStale.count).reduce(0, +)) | \(d.map(\.relabeled).reduce(0, +)) | \(d.map(\.widened).reduce(0, +)) |\n"
        }

        // Sentences.
        let quoted = rows.filter { $0.sentence.outcome == .quoted }
        let raw = quoted.filter { $0.sentence.diagnostics.rawSentence != nil }
        let passedCheck = raw.filter { $0.sentence.sentence != nil }
        let judged = raw.filter { $0.judge != nil }
        let judgedSupported = judged.filter { $0.judge!.supported }
        let both = raw.filter { $0.sentence.sentence != nil && $0.judge?.supported == true }
        text += """

        ## AI sentences

        Of \(quoted.count) quoted answers, \(raw.count) had a sentence. The deterministic check (numbers, dates and names must be in the quotes) passed \(passedCheck.count). \
        The on-device second opinion judged \(judgedSupported.count) of \(judged.count) supported\(rows.contains { $0.judgeError != nil } ? " (\(rows.filter { $0.judgeError != nil }.count) judge requests failed)" : ""). Both passed: \(both.count).

        """

        // Event dates.
        let retro = eventDateRows(rows)
        let quoteHasYear = retro.filter { item in item.row.quotes.citations.contains { c in item.years.contains { show(c)?.text.contains($0) == true } } }
        let sentenceHasYear = retro.filter { item in item.years.contains { item.row.sentence.diagnostics.rawSentence?.contains($0) == true } }
        text += "\nRetrospective questions (\(retro.count)): a quote states the event year in \(quoteHasYear.count) (quotes only); the raw sentence states it in \(sentenceHasYear.count).\n"

        // Latency and context.
        text += "\n## Latency and context (Mac)\n\n| Variant | Search median | Generation median / p95 | First output median | Whole answer median / p95 | Prompt tokens median / max | Model-reported input max |\n| --- | --- | --- | --- | --- | --- | --- |\n"
        for (name, pick) in variants.dropFirst() {
            let d = rows.map { pick($0).diagnostics }.filter { $0.generationSeconds > 0 }
            let total = d.map { $0.searchSeconds + $0.packSeconds + $0.generationSeconds }
            text += "| \(name) | \(seconds(median(d.map(\.searchSeconds)))) | \(seconds(median(d.map(\.generationSeconds)))) / \(seconds(percentile(d.map(\.generationSeconds), 0.95))) | \(seconds(median(d.compactMap(\.firstOutputSeconds)))) | \(seconds(median(total))) / \(seconds(percentile(total, 0.95))) | \(Int(median(d.map { Double($0.promptTokens) }))) / \(d.map(\.promptTokens).max() ?? 0) | \(d.compactMap(\.inputTokens).max().map(String.init) ?? "n/a") |\n"
        }
        let judgeTimes = rows.compactMap { $0.judge?.seconds }
        text += "\nSecond-opinion judge: median \(seconds(median(judgeTimes))), p95 \(seconds(percentile(judgeTimes, 0.95))). Packing (token counting) median \(seconds(median(rows.map(\.sentence.diagnostics.packSeconds)))).\n"
        return text
    }

    static func details(rows: [Row], calendar: Calendar, show: (VerifiedQuote) -> VerifiedQuote.Shown?) -> String {
        let format = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: calendar.timeZone)
        func quotes(_ answer: JournalAnswer) -> String {
            answer.citations.map { c in
                guard let shown = show(c) else { return "  - [\(c.entry)] (no longer matches the journal)" }
                let audio = shown.audioStart.map { String(format: " @%.1fs", $0) } ?? ""
                return "  - [\(c.entry), \(c.recordedAt.formatted(format))\(audio)] \"\(shown.text)\""
            }.joined(separator: "\n")
        }
        var text = "\n## Every answer (for the claim-support review)\n"
        for row in rows {
            let q = row.question
            text += "\n### \(q.id) (\(q.mode.rawValue), expect \(q.expect.rawValue)): \(q.question)\n\n"
            text += "Key: \(q.answer)\(q.mustNotClaim.isEmpty ? "" : " Must not claim: \(q.mustNotClaim.joined(separator: "; ")).")\n\n"
            text += "- Quotes only: \(row.quotes.headline) (model found: \(row.quotes.diagnostics.modelSaidFound.map(String.init) ?? "-"))\n\(quotes(row.quotes))\n"
            if !row.quotes.related.isEmpty { text += "  - Closest search results shown below: \(row.quotes.related.map(\.entry).joined(separator: ", "))\n" }
            let s = row.sentence
            text += "- Quotes + sentence: \(s.headline)\n\(quotes(s))\n"
            text += "  - Sentence: \(s.diagnostics.rawSentence.map { "\"\($0)\"" } ?? "none")"
            text += s.diagnostics.sentenceProblems.isEmpty ? "" : " — withheld by check: \(s.diagnostics.sentenceProblems.joined(separator: ", "))"
            text += row.judge.map { " — judge: \($0.supported ? "supported" : "unsupported")" } ?? ""
            text += "\n"
            if let error = s.diagnostics.error ?? row.quotes.diagnostics.error { text += "  - Error: \(error)\n" }
        }
        return text
    }

    // MARK: Helpers

    static func median(_ values: [Double]) -> Double { percentile(values, 0.5) }

    static func percentile(_ values: [Double], _ p: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, Int((Double(sorted.count - 1) * p).rounded()))]
    }

    static func seconds(_ value: Double) -> String { String(format: "%.2f s", value) }

    /// Resident memory of Apple's on-device inference process, which iOS charges to the system, not the app.
    /// Mac only: an iPhone app can't list other processes, so on iOS this is nil.
    static func inferenceServiceMB() -> Int? {
        #if os(macOS)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "rss=,comm="]
        let pipe = Pipe()
        process.standardOutput = pipe
        do { try process.run() } catch { return nil }
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        let kilobytes = output.split(separator: "\n")
            .filter { $0.contains("InferenceProvider") }
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "") }
        return kilobytes.isEmpty ? nil : kilobytes.reduce(0, +) / 1024
        #else
        return nil
        #endif
    }
}
