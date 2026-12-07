import Darwin
import Foundation
import Testing
@testable import UnfoldKit

/// Scoring checks, the keyword baseline, and scoring of other systems' runs.
/// The baseline runs with every `./scripts/test.sh` and prints its report;
/// UNFOLD_BENCHMARK_REPORT=path also saves it. UNFOLD_BENCHMARK_RUN=path
/// scores a run file from another system (format in the evaluation doc).
@Suite("Memory benchmark runs", .serialized)
struct BenchmarkRunTests {
    // MARK: Scoring

    @Test("A run that returns exactly the evidence scores perfectly and abstains where it should")
    func perfectRetrievalScoresPerfectly() throws {
        let (_, key) = try MemoryBenchmark.load()
        var run: RetrievalScores.Run = [:]
        for question in key.questions where question.expect != .abstain {
            let groups = question.evidence.filter(\.isRequired).map(\.group)
            run[question.id] = Self.unique(groups.compactMap { group in question.evidence.first { $0.group == group }?.entry })
        }
        let scores = RetrievalScores(key: key, run: run)
        #expect(scores.recallAt5 == 1)
        #expect(scores.recallAt10 == 1)
        #expect(scores.precisionAtR == 1)
        #expect(scores.timeCoverage == 1)
        #expect(scores.contradictionCoverage == 1)
        #expect(scores.decoyRate == 0)
        #expect(scores.abstained == scores.abstainQuestions)
        #expect(scores.falseAbstentions == 0)
    }

    @Test("A run that finds nothing scores zero and counts as abstaining everywhere")
    func emptyRetrievalScoresZero() throws {
        let (_, key) = try MemoryBenchmark.load()
        let scores = RetrievalScores(key: key, run: [:])
        #expect(scores.recallAt5 == 0)
        #expect(scores.precisionAtR == 0)
        #expect(scores.abstained == scores.abstainQuestions)
        #expect(scores.falseAbstentions == scores.answerableQuestions)
    }

    @Test("A decoy ranked above the evidence counts against the run")
    func decoysAboveEvidenceAreCounted() throws {
        let (_, key) = try MemoryBenchmark.load()
        var run: RetrievalScores.Run = [:]
        for question in key.questions {
            run[question.id] = Self.unique(question.decoys.map(\.entry) + question.evidence.map(\.entry))
        }
        #expect(RetrievalScores(key: key, run: run).decoyRate == 1)
    }

    @Test("Answers citing exactly the key's passages score perfectly; invented citations are invalid")
    func answerCitationsAreChecked() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let perfect = key.questions.map { question in
            BenchmarkAnswer(
                question: question.id,
                abstained: question.expect == .abstain,
                citations: question.expect == .abstain ? [] : question.evidence.filter(\.isRequired).map {
                    .init(entry: $0.entry, location: $0.location, length: $0.length, quote: $0.quote)
                }
            )
        }
        let scores = AnswerScores(key: key, journal: journal, answers: perfect)
        #expect(scores.citationValidity == 1)
        #expect(scores.citationAccuracy == 1)
        #expect(scores.evidenceCoverage == 1)
        #expect(scores.contradictionsBothSides == 1)
        #expect(scores.abstentionRate == 1)
        #expect(scores.falseAbstentionRate == 0)

        let invented = BenchmarkAnswer(question: "ask-01", abstained: false, citations: [
            .init(entry: "m999", location: 0, length: 10, quote: nil),
            .init(entry: "m012", location: 0, length: 100_000, quote: nil),
            .init(entry: "m012", location: 0, length: 4, quote: "Lies"),
        ])
        let bad = AnswerScores(key: key, journal: journal, answers: [invented])
        #expect(bad.citations == 3)
        #expect(bad.validCitations == 0)
        #expect(bad.invalid.count == 3)
    }

    // MARK: Baseline

    @Test("Keyword baseline: scores, timing and size against the answer key")
    func keywordBaseline() throws {
        let (journal, key) = try MemoryBenchmark.load()
        let clock = ContinuousClock()
        let memoryBefore = Self.memoryFootprint()

        var builds: [Duration] = []
        var index = KeywordBaseline(entries: journal.entries)
        for _ in 0..<5 {
            let start = clock.now
            index = KeywordBaseline(entries: journal.entries)
            builds.append(clock.now - start)
        }

        var run: RetrievalScores.Run = [:]
        for question in key.questions { run[question.id] = index.search(question.question) }
        var searches: [Duration] = []
        for _ in 0..<20 {
            for question in key.questions {
                let start = clock.now
                _ = index.search(question.question)
                searches.append(clock.now - start)
            }
        }
        let memoryAfter = Self.memoryFootprint()
        let indexBytes = try JSONEncoder().encode(index.postings).count
        let textBytes = journal.entries.reduce(0) { $0 + $1.transcript.utf8.count }

        let scores = RetrievalScores(key: key, run: run)
        let resources = """
        Index build: \(Self.ms(Self.median(builds))) ms median of 5. \
        Index size: \(indexBytes) bytes as JSON postings, \(String(format: "%.1f", Double(indexBytes) / Double(textBytes)))x the \(textBytes) bytes of transcript text. \
        Search: \(Self.ms(Self.median(searches))) ms median, \(Self.ms(Self.percentile(searches, 0.95))) ms p95 over \(searches.count) warm searches. \
        Memory footprint change: \((memoryAfter - memoryBefore) / 1024) KB (noisy at this size).
        """
        let report = Self.report(system: "Keyword baseline (BM25, whole entries)", journal: journal, key: key, scores: scores) + "\n" + resources + "\n"
        print(report)
        if let path = ProcessInfo.processInfo.environment["UNFOLD_BENCHMARK_REPORT"] {
            try report.write(toFile: path, atomically: true, encoding: .utf8)
        }
        #expect(run == key.questions.reduce(into: [:]) { $0[$1.id] = index.search($1.question) }, "The baseline isn't deterministic")
        #expect((0...1).contains(scores.recallAt5))
    }

    // MARK: Other systems

    struct RunFile: Decodable {
        struct Retrieval: Decodable {
            let question: String
            let entries: [String]
        }

        let system: String
        let retrieval: [Retrieval]?
        let answers: [BenchmarkAnswer]?
    }

    @Test(
        "Scores a run file from another system",
        .enabled(if: ProcessInfo.processInfo.environment["UNFOLD_BENCHMARK_RUN"] != nil)
    )
    func scoreRunFile() throws {
        let path = try #require(ProcessInfo.processInfo.environment["UNFOLD_BENCHMARK_RUN"])
        let file = try JSONDecoder().decode(RunFile.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        let (journal, key) = try MemoryBenchmark.load()
        if let retrieval = file.retrieval {
            let run = Dictionary(retrieval.map { ($0.question, $0.entries) }, uniquingKeysWith: { first, _ in first })
            print(Self.report(system: file.system, journal: journal, key: key, scores: RetrievalScores(key: key, run: run)))
        }
        if let answers = file.answers {
            let scores = AnswerScores(key: key, journal: journal, answers: answers)
            print("""
            # \(file.system): answers

            Citation validity: \(Self.f(scores.citationValidity)) (\(scores.validCitations) of \(scores.citations))
            Citation accuracy: \(Self.f(scores.citationAccuracy))
            Evidence coverage: \(Self.f(scores.evidenceCoverage))
            Contradictions with every side cited: \(Self.f(scores.contradictionsBothSides))
            Abstention: \(Self.f(scores.abstentionRate)); false abstention: \(Self.f(scores.falseAbstentionRate))
            Invalid citations: \(scores.invalid.isEmpty ? "none" : scores.invalid.joined(separator: "; "))
            Claim support, fabrication, no-change, embedded instructions and sensitive entries: review by hand.
            """)
        }
    }
}

extension BenchmarkRunTests {
    static func report(system: String, journal: BenchmarkJournal, key: BenchmarkKey, scores: RetrievalScores) -> String {
        var text = """
        # \(system)

        Journal version \(journal.version), answer key version \(key.version): \(journal.entries.count) entries, \(key.questions.count) questions.

        | Measure | Score |
        | --- | --- |
        | Recall@5 | \(f(scores.recallAt5)) |
        | Recall@10 | \(f(scores.recallAt10)) |
        | Precision@R | \(f(scores.precisionAtR)) |
        | Time coverage (Trace) | \(f(scores.timeCoverage)) |
        | Contradiction coverage | \(f(scores.contradictionCoverage)) |
        | Decoy rate | \(f(scores.decoyRate)) |
        | Abstained on missing-answer questions | \(scores.abstained) of \(scores.abstainQuestions) |
        | Abstained on answerable questions | \(scores.falseAbstentions) of \(scores.answerableQuestions) |

        Recall@5 by mode: \(BenchmarkKey.Mode.allCases.map { "\($0.rawValue) \(f(scores.recallAt5ByMode[$0] ?? 0))" }.joined(separator: ", ")).

        | Question | Recall@5 | Recall@10 | Decoy first | Top 5 |
        | --- | --- | --- | --- | --- |

        """
        for row in scores.perQuestion {
            text += "| \(row.id) | \(row.recallAt5.map(f) ?? "-") | \(row.recallAt10.map(f) ?? "-") | \(row.decoyFirst ? "yes" : "") | \(row.top.joined(separator: " ")) |\n"
        }
        return text
    }

    static func f(_ value: Double) -> String { String(format: "%.2f", value) }
    static func ms(_ duration: Duration) -> String { String(format: "%.3f", Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1000) }
    static func median(_ values: [Duration]) -> Duration { percentile(values, 0.5) }
    static func percentile(_ values: [Duration], _ p: Double) -> Duration {
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, Int((Double(sorted.count) * p).rounded(.down)))]
    }

    static func unique(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }

    /// The process's physical memory footprint, as Xcode's memory gauge reports it.
    static func memoryFootprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }
}
