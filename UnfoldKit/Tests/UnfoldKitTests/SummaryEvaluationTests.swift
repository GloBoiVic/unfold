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

        for entry in journal.entries where only?.contains(entry.id) ?? true {
            let words = QuoteLocator.wordCount(entry.transcript)
            let target = EntrySummarizer.sentenceTarget(forWords: words)
            let entryStart = Date.now
            report += "\n## \(entry.id) (\(words) words, target \(target.lowerBound)-\(target.upperBound) sentences)\n\n"
            do {
                let result = try await summarizer.summarize(entry.transcript)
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

/// The real summarizer with a smaller budget, to exercise the sectioned path.
private struct BudgetedSummarizer: Summarizing {
    let base: FoundationModelsSummarizer
    let budget: Int?

    var summaryVersion: Int { base.summaryVersion }
    var sectionTokenBudget: Int { budget ?? base.sectionTokenBudget }
    func availability() -> ModelAvailability { base.availability() }
    func tokenCount(for text: String) async -> Int { await base.tokenCount(for: text) }
    func summarize(_ request: SummaryRequest) async throws -> String { try await base.summarize(request) }
}
