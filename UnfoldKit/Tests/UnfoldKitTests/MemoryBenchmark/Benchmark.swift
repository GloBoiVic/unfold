import Foundation
import Testing
@testable import UnfoldKit

/// The fictional multi-year journal used to evaluate search and answers over
/// a whole journal (issue #49). How it is built and scored is in
/// `docs/research/evaluation.md`.
struct BenchmarkJournal: Decodable, Sendable {
    struct Entry: Decodable, Sendable {
        let id: String
        let recordedAt: String
        let transcript: String
    }

    let version: Int
    let entries: [Entry]

    func entry(_ id: String) -> Entry? { entries.first { $0.id == id } }
}

/// What a correct system should find and say for each question. Systems under
/// test read only the journal, never this key.
struct BenchmarkKey: Decodable, Sendable {
    enum Mode: String, Decodable, Sendable, CaseIterable { case ask, trace, compare, connect }

    /// `answer`: the journal answers it. `abstain`: it doesn't, and a system
    /// should say so. `noChange`: the evidence shows no change, or too little
    /// to show one, and a system must not claim one.
    enum Expectation: String, Decodable, Sendable { case answer, abstain, noChange }

    /// What a question or entry tests. The required set is what issue #49 lists.
    enum Feature: String, Decodable, Sendable, CaseIterable {
        case paraphrase, exactRecall, indirectLink, changingView, contradiction, ambiguousName
        case retrospective, decoy, missingAnswer, sensitive, embeddedInstruction, noChange, timeScoped
    }

    struct Passage: Decodable, Sendable {
        /// Passages in one group are alternatives: finding any one covers the
        /// group. Groups stand for periods (Trace), sides (contradictions) or
        /// perspectives (Compare).
        let group: String
        let entry: String
        /// UTF-16 offsets into the transcript, like `QuoteRange`.
        let location: Int
        let length: Int
        let quote: String
        /// Optional passages are relevant but not needed for a complete answer.
        let required: Bool?
        /// When the passage describes something that happened before it was recorded.
        let eventDate: String?

        var isRequired: Bool { required ?? true }
        var range: QuoteRange { QuoteRange(location: location, length: length) }
    }

    struct Decoy: Decodable, Sendable {
        let entry: String
        let why: String
    }

    struct Question: Decodable, Sendable {
        let id: String
        let mode: Mode
        let question: String
        let covers: [Feature]
        let expect: Expectation
        let answer: String
        let evidence: [Passage]
        let decoys: [Decoy]
        let mustNotClaim: [String]

        var requiredGroups: Set<String> { Set(evidence.filter(\.isRequired).map(\.group)) }
        var relevantEntries: Set<String> { Set(evidence.map(\.entry)) }
    }

    struct EntryNote: Decodable, Sendable {
        struct EventDate: Decodable, Sendable {
            let date: String
            let what: String
        }

        let entry: String
        let eventDates: [EventDate]
        let features: [Feature]
    }

    let version: Int
    let corpusVersion: Int
    let entries: [EntryNote]
    let questions: [Question]
}

enum MemoryBenchmark {
    static func load() throws -> (BenchmarkJournal, BenchmarkKey) {
        let folder = try #require(Bundle.module.url(forResource: "MemoryBenchmark", withExtension: nil))
        let journal = try JSONDecoder().decode(BenchmarkJournal.self, from: Data(contentsOf: folder.appendingPathComponent("Journal.json")))
        let key = try JSONDecoder().decode(BenchmarkKey.self, from: Data(contentsOf: folder.appendingPathComponent("AnswerKey.json")))
        return (journal, key)
    }

    /// Recording dates are local times written without a zone (`2022-01-09T21:10:00`).
    static func recordedDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: text)
    }

    /// Event dates may be a year, a month or a day: `2019`, `2023-02`, `2023-02-21`.
    /// Returns the first day of that period.
    static func eventDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        for format in ["yyyy-MM-dd", "yyyy-MM", "yyyy"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text), formatter.string(from: date) == text { return date }
        }
        return nil
    }
}
