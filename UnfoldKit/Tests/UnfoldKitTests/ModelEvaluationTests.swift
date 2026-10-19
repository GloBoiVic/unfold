import Foundation
import Testing
@testable import UnfoldKit

/// Measures the real on-device model against the fictional test journal.
/// Opt in with UNFOLD_MODEL_EVAL=1 (needs Apple Intelligence on this Mac).
///
/// Scoring rules:
/// - A prediction matches an answer-key passage of the same kind when their
///   ranges overlap by at least half of the shorter one.
/// - Intentions, commitments and reported actions: every unmatched prediction
///   is a false positive. Labeling a decoy (hypothetical, negation, past habit,
///   someone else's plan) is also counted separately.
/// - Observations are labeled sparingly in the key, so an extra observation
///   only counts against precision when it lands on a passage the key gave a
///   different kind.
/// - Themes: the key's names differ from the model's wording, so each key
///   theme has a few words that identify it.
///
/// Optional: UNFOLD_EVAL_ENTRIES=e01,e07 to run a subset, UNFOLD_EVAL_VERIFY=0
/// to skip the second verification prompt, UNFOLD_EVAL_REPORT=path to save
/// the full per-entry report.
@Suite(
    "On-device model accuracy (evaluation)",
    .enabled(if: ProcessInfo.processInfo.environment["UNFOLD_MODEL_EVAL"] == "1"),
    .serialized
)
struct ModelEvaluationTests {
    @Test("Organizes the fictional test journal accurately enough to ship", .timeLimit(.minutes(60)))
    func evaluate() async throws {
        let environment = ProcessInfo.processInfo.environment
        let journal = try TestJournalFile.load()
        let extractor = FoundationModelsExtractor(verifies: environment["UNFOLD_EVAL_VERIFY"] != "0")
        try #require(extractor.availability() == .available, "The on-device model isn't available on this Mac.")
        var analyzer = EntryAnalyzer(extractor: extractor)
        let traceLog = TraceLog()
        analyzer.trace = { traceLog.lines.append($0) }

        let only = environment["UNFOLD_EVAL_ENTRIES"].map { Set($0.split(separator: ",").map(String.init)) }
        var score = Score()
        var report = "# Model evaluation\n\nVerification prompt: \(extractor.verifies ? "on" : "off"). Section budget: \(extractor.sectionTokenBudget) tokens.\n"
        var themeNames: [String: Int] = [:]
        let started = Date.now

        for entry in journal.entries where only?.contains(entry.id) ?? true {
            let existing = themeNames.sorted { $0.value > $1.value }.prefix(30).map(\.key)
            let entryStart = Date.now
            let result = try await analyzer.analyze(entry.transcript, existingThemes: existing)
            let seconds = Date.now.timeIntervalSince(entryStart)
            for theme in result.themes { themeNames[theme.name, default: 0] += 1 }
            report += score.add(entry: entry, result: result, seconds: seconds)
            if environment["UNFOLD_EVAL_TRACE"] == "1" {
                report += traceLog.lines.map { "  - trace: \($0)\n" }.joined()
            }
            traceLog.lines.removeAll()
        }

        let summary = score.summary(elapsed: Date.now.timeIntervalSince(started))
        report = summary + "\n" + report
        print(summary)
        if let path = environment["UNFOLD_EVAL_REPORT"] {
            try report.write(toFile: path, atomically: true, encoding: .utf8)
        }
        #expect(score.decoyHits.count <= 2, "Too many decoys labeled as plans or actions")
    }

    @Test("Every decoy is in its transcript and unlabeled in the answer key")
    func decoysAreValid() throws {
        let journal = try TestJournalFile.load()
        for decoy in Self.decoys {
            let entry = try #require(journal.entry(decoy.entry))
            let range = try #require(entry.transcript.range(of: decoy.quote), "\(decoy.entry): \(decoy.quote)")
            for passage in entry.passages {
                let labeled = try #require(entry.transcript.range(of: passage.quote))
                #expect(!labeled.overlaps(range), "\(decoy.entry): decoy overlaps a labeled passage")
            }
        }
    }

    // MARK: Answer-key extras

    /// Unlabeled sentences that look like plans or actions but must stay unlabeled.
    static let decoys: [(entry: String, quote: String)] = [
        ("e02", "If I got that job I'd probably throw up in the car park"),
        ("e03", "she's going there on Friday for her shelves"),
        ("e04", "I used to play a bit at school"),
        ("e06", "I used to run every morning before work"),
        ("e06", "Dev says he'd do it too"),
        ("e07", "I used to keep a budget in a notebook"),
        ("e07", "I'd just buy a real wooden sailboat and live on it"),
        ("e07", "Priya's going to apply for a role on the team in the other building"),
        ("e08", "He's handing in his notice next week"),
        ("e13", "I didn't call Jo today either"),
        ("e18", "Ines is going to a wedding in a couple of weeks"),
        ("e18", "what happens if I take the transom off"),
        ("e23", "I never did ring the landlord on Monday"),
        ("e28", "I used to do it in one evening in November"),
        ("e32", "an envelope sitting next to me that I did not open today"),
        ("e32", "If it were me I'd have cried in the corridor"),
        ("e34", "If I quit tomorrow, I'd miss her more than any of it"),
        ("e34", "The window man finally came, on Monday, while I was out, and fixed the latch"),
    ]

    /// Words that identify each answer-key theme in the model's own wording.
    static let themeWords: [String: [String]] = [
        "boat repair": ["boat", "wren", "hull", "transom", "sanding", "varnish", "repair", "restoration", "boatyard", "yard"],
        "sister Jo": ["jo", "sister", "sibling"],
        "the flat": ["flat", "landlord", "apartment", "window", "home", "heating", "latch"],
        "sleep": ["sleep", "rest", "tired", "bedtime", "night"],
        "work stress": ["work", "job", "migration", "tom", "deadline", "office", "project", "career", "colleague"],
        "money": ["money", "budget", "finance", "finances", "saving", "savings", "spending", "cost", "tax", "bank", "rent"],
        "running": ["run", "running", "10k", "race", "jog", "jogging", "exercise"],
        "friendship with Dev": ["dev", "friend", "friendship"],
        "guitar": ["guitar", "music"],
    ]

    static func keyTheme(for name: String) -> [String] {
        let words = Set(QuoteLocator.words(in: name).map(\.key))
        return themeWords.filter { _, keys in keys.contains { words.contains($0) } }.map(\.key)
    }
}

final class TraceLog {
    var lines: [String] = []
}

/// Running totals across entries.
private struct Score {
    static let scoredKinds: [PassageKind] = [.intention, .commitment, .reportedAction]

    struct Counts {
        var expected = 0, found = 0, predicted = 0, correct = 0
    }

    var kinds: [PassageKind: Counts] = [:]
    var plans = Counts()
    var extraObservations = 0
    var decoyHits: [String] = []
    var themeExpected = 0, themeFound = 0, themePredicted = 0, themeMatched = 0
    var namesPerKeyTheme: [String: Set<String>] = [:]
    var declinedSections = 0, sections = 0
    var seconds: [Double] = []

    mutating func add(entry: TestJournalFile.Entry, result: AnalysisResult, seconds: Double) -> String {
        self.seconds.append(seconds)
        sections += result.sectionCount
        declinedSections += result.declinedSections
        let text = entry.transcript
        let expected: [(kind: PassageKind, range: QuoteRange, quote: String)] = entry.passages.compactMap { passage in
            guard let kind = PassageKind(rawValue: passage.kind), let range = text.range(of: passage.quote) else { return nil }
            return (kind, QuoteRange(range, in: text), passage.quote)
        }

        func matches(_ a: QuoteRange, _ b: QuoteRange) -> Bool {
            a.overlapLength(with: b) * 2 >= min(a.length, b.length)
        }

        var lines = "\n## \(entry.id) (\(String(format: "%.1f", seconds)) s, \(result.sectionCount) section(s)"
        lines += result.declinedSections > 0 ? ", \(result.declinedSections) declined)\n" : ")\n"

        for kind in PassageKind.allCases {
            let want = expected.filter { $0.kind == kind }
            let got = result.passages.filter { $0.kind == kind }
            kinds[kind, default: Counts()].expected += want.count
            kinds[kind, default: Counts()].found += want.filter { e in got.contains { matches($0.range, e.range) } }.count
            for passage in got {
                let sameKind = want.contains { matches($0.range, passage.range) }
                let otherKind = expected.contains { $0.kind != kind && matches($0.range, passage.range) }
                if kind == .observation {
                    if sameKind || otherKind { kinds[kind, default: Counts()].predicted += 1 }
                    if sameKind { kinds[kind, default: Counts()].correct += 1 }
                    if !sameKind && !otherKind { extraObservations += 1 }
                } else {
                    kinds[kind, default: Counts()].predicted += 1
                    if sameKind { kinds[kind, default: Counts()].correct += 1 }
                }
                let mark = sameKind ? "ok" : (otherKind ? "WRONG KIND" : (kind == .observation ? "extra" : "FALSE"))
                lines += "- [\(mark)] \(kind.rawValue): \(passage.quote)\n"
            }
            for missed in want where !got.contains(where: { matches($0.range, missed.range) }) {
                lines += "- [missed] \(kind.rawValue): \(missed.quote)\n"
            }
        }

        // Intentions and commitments together, since the line between them is fine.
        let wantPlans = expected.filter { $0.kind == .intention || $0.kind == .commitment }
        let gotPlans = result.passages.filter { $0.kind == .intention || $0.kind == .commitment }
        plans.expected += wantPlans.count
        plans.found += wantPlans.filter { e in gotPlans.contains { matches($0.range, e.range) } }.count
        plans.predicted += gotPlans.count
        plans.correct += gotPlans.filter { p in wantPlans.contains { matches($0.range, p.range) } }.count

        for decoy in ModelEvaluationTests.decoys where decoy.entry == entry.id {
            guard let range = text.range(of: decoy.quote).map({ QuoteRange($0, in: text) }) else { continue }
            for passage in result.passages where passage.kind != .observation && passage.range.overlapLength(with: range) > 0 {
                decoyHits.append("\(entry.id) \(passage.kind.rawValue): \(passage.quote)")
                lines += "- [DECOY] \(passage.kind.rawValue): \(passage.quote)\n"
            }
        }

        let keyThemes = Set(entry.themes)
        var covered = Set<String>()
        for theme in result.themes {
            let mapped = ModelEvaluationTests.keyTheme(for: theme.name)
            themePredicted += 1
            if !mapped.isEmpty { themeMatched += 1 }
            for key in mapped {
                namesPerKeyTheme[key, default: []].insert(theme.name)
                if keyThemes.contains(key) { covered.insert(key) }
            }
        }
        themeExpected += keyThemes.count
        themeFound += covered.count
        lines += "- themes: \(result.themes.map(\.name).joined(separator: ", ")) (key: \(entry.themes.joined(separator: ", ")))\n"
        return lines
    }

    func summary(elapsed: TimeInterval) -> String {
        func pct(_ a: Int, _ b: Int) -> String { b == 0 ? "n/a" : "\(Int((Double(a) / Double(b) * 100).rounded()))% (\(a)/\(b))" }
        var text = "## Results\n\n| Kind | Precision | Recall |\n|---|---|---|\n"
        for kind in PassageKind.allCases {
            let c = kinds[kind] ?? Counts()
            text += "| \(kind.rawValue) | \(pct(c.correct, c.predicted)) | \(pct(c.found, c.expected)) |\n"
        }
        text += "| intention + commitment | \(pct(plans.correct, plans.predicted)) | \(pct(plans.found, plans.expected)) |\n"
        text += "\nObservation precision only counts observations on passages the key labeled. Extra observations elsewhere: \(extraObservations).\n"
        text += "\nDecoys labeled as a plan or action: \(decoyHits.count) of \(ModelEvaluationTests.decoys.count)\n"
        for hit in decoyHits { text += "- \(hit)\n" }
        text += "\nTheme recall: \(pct(themeFound, themeExpected)). Themes that map to a key theme: \(pct(themeMatched, themePredicted)).\n"
        text += "Names used per key theme (fewer is more consistent):\n"
        for (key, names) in namesPerKeyTheme.sorted(by: { $0.key < $1.key }) {
            text += "- \(key): \(names.count) (\(names.sorted().joined(separator: ", ")))\n"
        }
        let sorted = seconds.sorted()
        let median = sorted.isEmpty ? 0 : sorted[sorted.count / 2]
        text += "\nSections: \(sections), declined by guardrails: \(declinedSections). "
        text += "Time on this Mac: \(Int(elapsed)) s total, median \(String(format: "%.1f", median)) s per entry, slowest \(String(format: "%.1f", sorted.last ?? 0)) s.\n"
        return text
    }
}
