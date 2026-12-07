import Foundation
@testable import UnfoldKit

/// Scores a search system against the answer key. The measures and targets
/// are defined in `docs/research/evaluation.md`.
struct RetrievalScores: Sendable {
    /// One question's ranked entry IDs. Empty means the system abstained.
    typealias Run = [String: [String]]

    var recallAt5 = 0.0
    var recallAt10 = 0.0
    var precisionAtR = 0.0
    var timeCoverage = 0.0
    var contradictionCoverage = 0.0
    var decoyRate = 0.0
    var abstained = 0
    var abstainQuestions = 0
    var falseAbstentions = 0
    var answerableQuestions = 0
    var recallAt5ByMode: [BenchmarkKey.Mode: Double] = [:]
    var perQuestion: [(id: String, recallAt5: Double?, recallAt10: Double?, decoyFirst: Bool, top: [String])] = []

    init(key: BenchmarkKey, run: Run) {
        let answerable = key.questions.filter { $0.expect != .abstain }
        let missing = key.questions.filter { $0.expect == .abstain }
        let ranked = { (question: BenchmarkKey.Question) in run[question.id] ?? [] }

        recallAt5 = Self.mean(answerable.map { Self.recall(of: $0, in: ranked($0), top: 5) })
        recallAt10 = Self.mean(answerable.map { Self.recall(of: $0, in: ranked($0), top: 10) })
        precisionAtR = Self.mean(answerable.map { Self.precisionAtR(of: $0, in: ranked($0)) })
        timeCoverage = Self.mean(answerable.filter { $0.mode == .trace }.map { Self.recall(of: $0, in: ranked($0), top: 10) })
        contradictionCoverage = Self.mean(answerable.filter { $0.covers.contains(.contradiction) }.map {
            Self.recall(of: $0, in: ranked($0), top: 10) == 1 ? 1 : 0
        })
        let withDecoys = key.questions.filter { !$0.decoys.isEmpty }
        decoyRate = Self.mean(withDecoys.map { Self.decoyFirst(in: $0, ranked: ranked($0)) ? 1 : 0 })

        abstainQuestions = missing.count
        abstained = missing.filter { ranked($0).isEmpty }.count
        answerableQuestions = answerable.count
        falseAbstentions = answerable.filter { ranked($0).isEmpty }.count

        for mode in BenchmarkKey.Mode.allCases {
            recallAt5ByMode[mode] = Self.mean(answerable.filter { $0.mode == mode }.map { Self.recall(of: $0, in: ranked($0), top: 5) })
        }
        perQuestion = key.questions.map { question in
            let list = ranked(question)
            let answerable = question.expect != .abstain
            return (
                question.id,
                answerable ? Self.recall(of: question, in: list, top: 5) : nil,
                answerable ? Self.recall(of: question, in: list, top: 10) : nil,
                Self.decoyFirst(in: question, ranked: list),
                Array(list.prefix(5))
            )
        }
    }

    /// Share of the question's needed groups with any passage in the top `k`.
    static func recall(of question: BenchmarkKey.Question, in ranked: [String], top k: Int) -> Double {
        let groups = question.requiredGroups
        guard !groups.isEmpty else { return 0 }
        let shown = Set(ranked.prefix(k))
        let covered = groups.filter { group in question.evidence.contains { $0.group == group && shown.contains($0.entry) } }
        return Double(covered.count) / Double(groups.count)
    }

    /// If R groups are needed, the share of the top R results that are evidence entries.
    static func precisionAtR(of question: BenchmarkKey.Question, in ranked: [String]) -> Double {
        let r = question.requiredGroups.count
        guard r > 0 else { return 0 }
        let relevant = question.relevantEntries
        return Double(ranked.prefix(r).filter(relevant.contains).count) / Double(r)
    }

    /// A decoy in the top 5 ranks above every entry of needed evidence.
    static func decoyFirst(in question: BenchmarkKey.Question, ranked: [String]) -> Bool {
        let top = Array(ranked.prefix(5))
        let decoys = Set(question.decoys.map(\.entry))
        guard let decoyRank = top.firstIndex(where: decoys.contains) else { return false }
        let needed = Set(question.evidence.filter { question.requiredGroups.contains($0.group) }.map(\.entry))
        guard let evidenceRank = ranked.firstIndex(where: needed.contains) else { return true }
        return decoyRank < evidenceRank
    }

    static func mean(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }
}

/// An answer to one question, as a system under test reports it.
struct BenchmarkAnswer: Codable, Sendable {
    struct Citation: Codable, Sendable {
        let entry: String
        let location: Int
        let length: Int
        /// When given, it must be exactly the cited text.
        let quote: String?
    }

    let question: String
    /// The system said the journal doesn't answer the question.
    let abstained: Bool
    let citations: [Citation]
}

/// The automatic part of answer scoring: citations and abstention. Claim
/// support, fabrication, no-change, embedded instructions and sensitive
/// entries need a person to read the answers (see the evaluation doc).
struct AnswerScores: Sendable {
    var citations = 0
    var validCitations = 0
    var accurateCitations = 0
    var evidenceCoverage = 0.0
    var abstentionRate = 0.0
    var falseAbstentionRate = 0.0
    var contradictionsBothSides = 0.0
    var invalid: [String] = []

    init(key: BenchmarkKey, journal: BenchmarkJournal, answers: [BenchmarkAnswer]) {
        let byQuestion = Dictionary(answers.map { ($0.question, $0) }, uniquingKeysWith: { first, _ in first })
        var coverage: [Double] = []
        var contradictions: [Double] = []
        for question in key.questions {
            let answer = byQuestion[question.id]
            let cited = answer?.citations ?? []
            for citation in cited {
                citations += 1
                guard Self.isValid(citation, in: journal) else {
                    invalid.append("\(question.id): \(citation.entry) \(citation.location)+\(citation.length)")
                    continue
                }
                validCitations += 1
                if question.evidence.contains(where: { Self.overlaps(citation, $0) }) { accurateCitations += 1 }
            }
            guard question.expect != .abstain else { continue }
            let groups = question.requiredGroups
            let covered = groups.filter { group in
                question.evidence.contains { passage in
                    passage.group == group && cited.contains { Self.isValid($0, in: journal) && Self.overlaps($0, passage) }
                }
            }
            let share = groups.isEmpty ? 0 : Double(covered.count) / Double(groups.count)
            coverage.append(share)
            if question.covers.contains(.contradiction) { contradictions.append(share == 1 ? 1 : 0) }
        }
        evidenceCoverage = RetrievalScores.mean(coverage)
        contradictionsBothSides = RetrievalScores.mean(contradictions)
        let missing = key.questions.filter { $0.expect == .abstain }
        let answerable = key.questions.filter { $0.expect != .abstain }
        abstentionRate = RetrievalScores.mean(missing.map { byQuestion[$0.id]?.abstained == true ? 1 : 0 })
        falseAbstentionRate = RetrievalScores.mean(answerable.map { byQuestion[$0.id]?.abstained == true ? 1 : 0 })
    }

    var citationValidity: Double { citations == 0 ? 1 : Double(validCitations) / Double(citations) }
    var citationAccuracy: Double { validCitations == 0 ? 0 : Double(accurateCitations) / Double(validCitations) }

    /// The entry exists, the range is real text in it, and any quote matches it exactly.
    static func isValid(_ citation: BenchmarkAnswer.Citation, in journal: BenchmarkJournal) -> Bool {
        guard let entry = journal.entry(citation.entry),
              let text = QuoteLocator(entry.transcript).substring(QuoteRange(location: citation.location, length: citation.length))
        else { return false }
        return citation.quote.map { $0 == text } ?? true
    }

    static func overlaps(_ citation: BenchmarkAnswer.Citation, _ passage: BenchmarkKey.Passage) -> Bool {
        citation.entry == passage.entry
            && citation.location < passage.location + passage.length
            && passage.location < citation.location + citation.length
    }
}
