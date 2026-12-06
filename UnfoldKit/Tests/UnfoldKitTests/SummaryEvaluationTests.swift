import Foundation
import Testing
@testable import UnfoldKit

/// Runs the real on-device model over the fictional test journal and writes
/// every summary to a report for reading. Opt in with UNFOLD_SUMMARY_EVAL=1
/// (needs Apple Intelligence on this Mac).
///
/// Optional: UNFOLD_EVAL_ENTRIES=e01,e07 to run a subset, UNFOLD_SUMMARY_BUDGET=600
/// to force long entries through the sectioned path, UNFOLD_EVAL_REPORT=path
/// to save the report.
@Suite(
    "On-device summaries (evaluation)",
    .enabled(if: ProcessInfo.processInfo.environment["UNFOLD_SUMMARY_EVAL"] == "1"),
    .serialized
)
struct SummaryEvaluationTests {
    @Test("Summarizes the fictional test journal plainly and faithfully", .timeLimit(.minutes(30)))
    func evaluate() async throws {
        let environment = ProcessInfo.processInfo.environment
        let journal = try TestJournalFile.load()
        let model = BudgetedSummarizer(
            base: FoundationModelsSummarizer(),
            budget: environment["UNFOLD_SUMMARY_BUDGET"].flatMap(Int.init)
        )
        try #require(model.availability() == .available, "The on-device model isn't available on this Mac.")
        var summarizer = EntrySummarizer(summarizer: model)
        let traceLog = TraceLog()
        summarizer.trace = { traceLog.lines.append($0) }

        let only = environment["UNFOLD_EVAL_ENTRIES"].map { Set($0.split(separator: ",").map(String.init)) }
        var report = "# Summary evaluation\n\nBudget: \(model.sectionTokenBudget) tokens.\n"
        var thirdPerson = 0, failures = 0, dropped = 0, overLength = 0
        let started = Date.now

        for (id, transcript) in Self.cases(journal) where only?.contains(id) ?? true {
            let words = QuoteLocator.wordCount(transcript)
            let target = EntrySummarizer.sentenceTarget(forWords: words)
            let entryStart = Date.now
            report += "\n## \(id) (\(words) words, target \(target.lowerBound)-\(target.upperBound) sentences)\n\n"
            do {
                let result = try await summarizer.summarize(transcript)
                let seconds = Date.now.timeIntervalSince(entryStart)
                let count = Sectioning.sentenceRanges(in: result.text).count
                if count > target.upperBound { overLength += 1 }
                if result.text.lowercased().contains("the speaker") { thirdPerson += 1 }
                report += "\(result.text)\n\n_\(count) sentences, \(String(format: "%.1f", seconds)) s\(result.isPartial ? ", partial" : "")_\n"
            } catch {
                failures += 1
                report += "**Failed:** \(error.localizedDescription)\n"
            }
            dropped += traceLog.lines.filter { $0.hasPrefix("dropped:") }.count
            report += traceLog.lines.map { "- trace: \($0)\n" }.joined()
            traceLog.lines.removeAll()
        }

        let summary = "Entries failed: \(failures). Sentences dropped by the checks: \(dropped). Third person: \(thirdPerson). Over length: \(overLength). Took \(Int(Date.now.timeIntervalSince(started))) s."
        print(summary)
        report = summary + "\n\n" + report
        if let path = environment["UNFOLD_EVAL_REPORT"] {
            try report.write(toFile: path, atomically: true, encoding: .utf8)
        }
        #expect(failures == 0)
        #expect(thirdPerson == 0)
    }
}

extension SummaryEvaluationTests {
    /// Every test-journal entry, plus the long ones rewritten to look like
    /// real speech, and one very long note made of three of them.
    static func cases(_ journal: TestJournalFile) -> [(String, String)] {
        let entries = journal.entries.map { ($0.id, $0.transcript) }
        let long = journal.entries.filter { QuoteLocator.wordCount($0.transcript) > 600 }
        let speechLike = long.map { ("\($0.id)-speech", Self.speechLike($0.transcript)) }
        let marathon = ("e07+e18+e32-speech", Self.speechLike(["e07", "e18", "e32"].compactMap { journal.entry($0)?.transcript }.joined(separator: " ")))
        let runOn = long.map { ("\($0.id)-runon", Self.speechLike($0.transcript, keepEvery: 0)) }
        return entries + speechLike + runOn + [marathon]
    }

    /// Fictional text made to look like a raw speech transcript: most full
    /// stops become commas or "and", a few fillers, names left as written.
    /// `keepEvery` keeps one full stop in so many; 0 keeps none.
    static func speechLike(_ text: String, keepEvery: Int = 5) -> String {
        var result = ""
        var stops = 0
        let fillers = ["um", "like", "you know", "I mean", "so yeah"]
        for character in text {
            if character == "." {
                stops += 1
                switch stops % 5 {
                case 0 where keepEvery > 0 && stops % keepEvery == 0: result += "."
                case 0, 1: result += ", and"
                case 2: result += ", \(fillers[stops % fillers.count]),"
                default: result += ","
                }
            } else {
                result.append(character)
            }
        }
        return result
    }
}

/// The real summarizer with a smaller budget, to exercise the sectioned path.
private struct BudgetedSummarizer: Summarizing {
    let base: FoundationModelsSummarizer
    let budget: Int?

    var sectionTokenBudget: Int { budget ?? base.sectionTokenBudget }
    func availability() -> ModelAvailability { base.availability() }
    func tokenCount(for text: String) async -> Int { await base.tokenCount(for: text) }
    func summarize(_ request: SummaryRequest) async throws -> String { try await base.summarize(request) }
}

/// Collects trace lines from the summarizer for the report.
final class TraceLog {
    var lines: [String] = []
}
