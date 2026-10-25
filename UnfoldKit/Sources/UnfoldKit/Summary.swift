import Foundation

/// Where an entry is in the summary step, which runs after transcription and
/// doesn't depend on organizing.
nonisolated public enum SummaryStatus: String, Codable, Sendable, CaseIterable {
    /// Waiting to be summarized once a transcript exists.
    case pending
    case summarizing
    case summarized
    /// Automatic attempts failed; `summaryFailureReason` says why.
    case failed
    /// The on-device model is off, still downloading, or not supported here.
    case waitingForModel
}

/// One request to the model: a whole entry, one part of a long entry, or the
/// notes on every part combined into the final summary.
nonisolated public struct SummaryRequest: Sendable, Equatable {
    nonisolated public enum Kind: Sendable, Equatable {
        case entry
        case part
        /// `text` is the parts' notes, in order.
        case combine
    }

    public var kind: Kind
    public var text: String
    public var sentences: ClosedRange<Int>

    public init(kind: Kind, text: String, sentences: ClosedRange<Int>) {
        self.kind = kind
        self.text = text
        self.sentences = sentences
    }
}

/// Writes summaries. The real one uses Apple's on-device model; tests use a fake.
/// Errors are reported as `ExtractionError`, like organizing.
public protocol Summarizing {
    /// Bump when prompts or rules change, so older summaries are written again.
    var summaryVersion: Int { get }
    /// How many tokens of transcript one request may hold.
    var sectionTokenBudget: Int { get }
    func availability() -> ModelAvailability
    func tokenCount(for text: String) async -> Int
    func summarize(_ request: SummaryRequest) async throws -> String
}

public struct SummaryResult: Sendable, Equatable {
    /// Sentences; a long entry's has one short paragraph per part, in order.
    public var text: String
    /// Some of the entry was declined by the model's guardrails and isn't covered.
    public var isPartial: Bool
    public var stats: SummaryStats
}

/// Counts from writing one summary, kept so a short summary can be explained
/// without showing any journal text.
nonisolated public struct SummaryStats: Codable, Hashable, Sendable {
    public var words = 0
    /// Most sentences the summary may have.
    public var target = 0
    /// Requests the transcript was split into; 1 for a single request.
    public var parts = 0
    public var declinedParts = 0
    /// Sentences the model wrote, before any checks.
    public var written = 0
    public var kept = 0
    /// Named someone or something not in the transcript.
    public var droppedForNames = 0
    /// Used interpretive or psychological words the speaker didn't.
    public var droppedForWording = 0
    /// Over the length allowed for the summary or a part.
    public var cutForLength = 0
    /// More notes than the summary had room for, so the model combined them.
    public var combined = false
    public var seconds = 0.0

    public init() {}
}

/// Summarizes one transcript in a few plain sentences, in the speaker's own
/// voice. Normal entries take one request. Long ones are split into about
/// equal parts, each summarized in a short paragraph and kept in order.
///
/// The model's text is checked before it is kept: a sentence naming someone
/// or something the speaker never mentioned, or using interpretive or
/// psychological words the speaker didn't use, is dropped.
public struct EntrySummarizer {
    public let summarizer: any Summarizing
    /// Notes each model answer and what was dropped; used by the evaluation.
    public var trace: ((String) -> Void)?
    static let maximumSplitDepth = 2

    public init(summarizer: any Summarizing) {
        self.summarizer = summarizer
    }

    /// About two sentences plus one for every 250 words (roughly a minute and
    /// a half of talking), between three and ten: 5 for a five-minute note,
    /// 10 from about fifteen minutes. Approved by the product owner.
    public static func sentenceTarget(forWords words: Int) -> ClosedRange<Int> {
        let most = min(maximumSentences, max(3, 2 + words / 250))
        return (most - 1)...most
    }

    static let maximumSentences = 10
    /// Longer targets are written part by part: asked for many sentences on a
    /// whole brain dump, the small model covers the first third and stops.
    static let oneRequestMaximum = 4
    static let sentencesPerPart = 2

    public func summarize(_ transcript: String) async throws -> SummaryResult {
        let started = Date.now
        var stats = SummaryStats()
        stats.words = QuoteLocator.wordCount(transcript)
        let target = Self.sentenceTarget(forWords: stats.words)
        stats.target = target.upperBound
        let budget = max(summarizer.sectionTokenBudget, 50)
        let tokens = await summarizer.tokenCount(for: transcript)

        var result: SummaryResult?
        if target.upperBound <= Self.oneRequestMaximum, tokens <= budget {
            do {
                stats.parts = 1
                let text = try await ask(SummaryRequest(kind: .entry, text: transcript, sentences: target))
                let kept = Self.check(text, against: transcript, maxSentences: target.upperBound, stats: &stats, dropped: drop)
                if !kept.isEmpty {
                    result = SummaryResult(text: kept.joined(separator: " "), isPartial: false, stats: stats)
                }
                // Otherwise nothing held up; shorter notes on smaller parts often do.
            } catch let error as ExtractionError where error == .declined || error == .sectionTooLong {
                // Fall through to parts, so one sensitive passage doesn't cost the whole summary.
            }
        }
        if result == nil {
            result = try await summarizeInParts(transcript, tokens: tokens, budget: budget, target: target, stats: stats)
        }
        result!.stats.seconds = Date.now.timeIntervalSince(started)
        return result!
    }

    /// Splits the entry into equal parts of about two sentences' worth each,
    /// so every part of a long note is covered and its order is kept. Only a
    /// note too long for that (over about forty minutes) has its notes combined.
    private func summarizeInParts(
        _ transcript: String, tokens: Int, budget: Int, target: ClosedRange<Int>, stats: SummaryStats
    ) async throws -> SummaryResult {
        var stats = stats
        let locator = QuoteLocator(transcript)
        let wanted = (target.upperBound + Self.sentencesPerPart - 1) / Self.sentencesPerPart
        let fitting = (tokens + budget - 1) / budget
        let partCount = max(2, wanted, fitting)
        // Small pieces, so a run-on transcript with few full stops still splits evenly.
        let sentences = await measuredSentences(in: transcript, maxTokens: max(10, min(budget, tokens / (partCount * 10))))
        let sections = Sectioning.evenSections(of: sentences, count: partCount)
        stats.parts = sections.count

        var paragraphs: [String] = []
        for (index, section) in sections.enumerated() {
            // Share the target out, earlier parts first.
            let share = target.upperBound / sections.count + (index < target.upperBound % sections.count ? 1 : 0)
            var notes: [String] = []
            try await notePart(
                section, sentences: sentences, count: max(1, share), depth: 0,
                locator: locator, notes: &notes, stats: &stats
            )
            if !notes.isEmpty { paragraphs.append(notes.joined(separator: " ")) }
        }
        guard !paragraphs.isEmpty else { throw stats.declinedParts > 0 ? ExtractionError.declined : SummaryError.nothingFaithful }

        let isPartial = stats.declinedParts > 0
        let noteSentences = paragraphs.reduce(0) { $0 + Sectioning.sentenceRanges(in: $1).count }
        if noteSentences > target.upperBound {
            do {
                var combined = stats
                combined.combined = true
                combined.kept = 0
                let text = try await ask(SummaryRequest(kind: .combine, text: paragraphs.joined(separator: "\n"), sentences: target))
                let kept = Self.check(text, against: transcript, maxSentences: target.upperBound, stats: &combined, dropped: drop)
                if !kept.isEmpty {
                    return SummaryResult(text: kept.joined(separator: " "), isPartial: isPartial, stats: combined)
                }
            } catch let error as ExtractionError where error == .declined || error == .sectionTooLong {
                // The notes are already checked; they stand in for the combined summary.
            }
        }
        return SummaryResult(text: paragraphs.joined(separator: "\n\n"), isPartial: isPartial, stats: stats)
    }

    private func notePart(
        _ section: Section, sentences: [Sentence], count: Int, depth: Int,
        locator: QuoteLocator, notes: inout [String], stats: inout SummaryStats
    ) async throws {
        guard let text = locator.substring(section.range) else { return }
        do {
            let note = try await ask(SummaryRequest(kind: .part, text: text, sentences: count...count))
            notes += Self.check(note, against: locator.text, maxSentences: count, stats: &stats, dropped: drop)
            return
        } catch let error as ExtractionError where error == .declined || error == .sectionTooLong {
            let halves = Sectioning.halves(of: section, sentences: sentences)
            guard depth < Self.maximumSplitDepth, halves.count == 2 else {
                stats.declinedParts += 1
                return
            }
            for half in halves {
                try await notePart(half, sentences: sentences, count: 1, depth: depth + 1, locator: locator, notes: &notes, stats: &stats)
            }
        }
    }

    private func drop(_ sentence: String) {
        trace?("dropped: \(sentence)")
    }

    private func ask(_ request: SummaryRequest) async throws -> String {
        do {
            let answer = try await summarizer.summarize(request)
            trace?("\(request.kind): \(answer)")
            return answer
        } catch {
            trace?("\(request.kind) failed: \(error.localizedDescription)")
            throw error
        }
    }

    /// Sentences no bigger than `maxTokens`; longer ones are cut into word runs.
    private func measuredSentences(in transcript: String, maxTokens: Int) async -> [Sentence] {
        let locator = QuoteLocator(transcript)
        var result: [Sentence] = []
        for range in Sectioning.sentenceRanges(in: transcript) {
            guard let text = locator.substring(range) else { continue }
            let tokens = await summarizer.tokenCount(for: text)
            if tokens <= maxTokens {
                result.append(Sentence(range: range, tokens: tokens))
                continue
            }
            let words = QuoteLocator.wordCount(text)
            let maxWords = max(1, words * maxTokens / max(tokens, 1) * 3 / 4)
            for piece in Sectioning.splitOversized(range, in: transcript, maxWords: maxWords) {
                guard let pieceText = locator.substring(piece) else { continue }
                result.append(Sentence(range: piece, tokens: await summarizer.tokenCount(for: pieceText)))
            }
        }
        return result
    }

    // MARK: Validation

    /// Words that interpret, judge or advise rather than report. Allowed only
    /// when the speaker used them; matched as word prefixes. Kept narrow:
    /// a broad list drops plain sentences from real speech.
    static let interpretiveWords = [
        "anxi", "stress", "depress", "overwhelm", "frustrat", "trauma", "coping", "therap",
        "struggl", "mental health", "emotion", "mood", "self-care", "wellbeing", "well-being",
        "mindful", "resilien", "seem", "should", "ought",
    ]

    /// The model's sentences that hold up, at most `maxSentences` of them,
    /// with what was written, dropped and cut added to `stats`.
    static func check(
        _ text: String, against transcript: String, maxSentences: Int,
        stats: inout SummaryStats, dropped: ((String) -> Void)? = nil
    ) -> [String] {
        let cleaned = clean(text)
        // A possessive ("Ines's") also counts as the plain name.
        let keys = QuoteLocator.words(in: transcript).map(\.key)
        let spoken = Set(keys + keys.filter { $0.hasSuffix("s") }.map { String($0.dropLast()) })
        let spokenLower = transcript.lowercased()
        var kept: [String] = []
        for range in Sectioning.sentenceRanges(in: cleaned) {
            guard let span = range.range(in: cleaned) else { continue }
            let sentence = String(cleaned[span])
            stats.written += 1
            if !namesAreSpoken(in: sentence, spoken: spoken) {
                stats.droppedForNames += 1
                dropped?(sentence)
            } else if hasUnspokenInterpretation(sentence, spokenLower: spokenLower) {
                stats.droppedForWording += 1
                dropped?(sentence)
            } else if kept.count == maxSentences {
                stats.cutForLength += 1
            } else {
                kept.append(sentence)
            }
        }
        stats.kept += kept.count
        return kept
    }

    /// `check` without the counts. Nil when nothing holds up.
    static func faithful(_ text: String, to transcript: String, maxSentences: Int) -> String? {
        var stats = SummaryStats()
        let kept = check(text, against: transcript, maxSentences: maxSentences, stats: &stats)
        return kept.isEmpty ? nil : kept.joined(separator: " ")
    }

    private static func clean(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["Summary:", "Summary -", "Here is a summary:", "Here's a summary:"]
        where result.lowercased().hasPrefix(prefix.lowercased()) {
            result = String(result.dropFirst(prefix.count))
        }
        result = result.replacingOccurrences(of: "\n", with: " ")
        while result.contains("  ") { result = result.replacingOccurrences(of: "  ", with: " ") }
        return result.trimmingCharacters(in: CharacterSet(charactersIn: "\"\u{201C}\u{201D} ").union(.whitespaces))
    }

    /// Every capitalized word after the first must be one the speaker said, so
    /// the model can't add people or places. A possessive counts as the name,
    /// and one letter's difference is allowed in longer words, because the
    /// model sometimes corrects a speech transcript's spelling of a name.
    private static func namesAreSpoken(in sentence: String, spoken: Set<String>) -> Bool {
        for (index, word) in QuoteLocator.words(in: sentence).enumerated() where index > 0 {
            let original = sentence[word.range]
            guard let first = original.first, first.isUppercase else { continue }
            if ["i", "im", "ive", "id", "ill"].contains(word.key) { continue }
            let key = word.key
            if spoken.contains(key) || (key.hasSuffix("s") && spoken.contains(String(key.dropLast()))) { continue }
            if key.count >= 4, spoken.contains(where: { isOneEditAway(key, $0) }) { continue }
            return false
        }
        return true
    }

    /// One letter added, removed or changed.
    static func isOneEditAway(_ a: String, _ b: String) -> Bool {
        let a = Array(a), b = Array(b)
        guard abs(a.count - b.count) <= 1 else { return false }
        var i = 0, j = 0, edits = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                i += 1; j += 1
                continue
            }
            edits += 1
            if edits > 1 { return false }
            if a.count > b.count { i += 1 } else if b.count > a.count { j += 1 } else { i += 1; j += 1 }
        }
        return edits + (a.count - i) + (b.count - j) <= 1
    }

    private static func hasUnspokenInterpretation(_ sentence: String, spokenLower: String) -> Bool {
        let lower = sentence.lowercased()
        return interpretiveWords.contains { term in
            containsWord(startingWith: term, in: lower) && !containsWord(startingWith: term, in: spokenLower)
        }
    }

    private static func containsWord(startingWith term: String, in text: String) -> Bool {
        var searchStart = text.startIndex
        while let found = text.range(of: term, range: searchStart..<text.endIndex) {
            let atWordStart = found.lowerBound == text.startIndex || !text[text.index(before: found.lowerBound)].isLetter
            if atWordStart { return true }
            searchStart = found.upperBound
        }
        return false
    }
}

nonisolated public enum SummaryError: LocalizedError, Equatable {
    /// Every sentence the model wrote added something the speaker didn't say.
    case nothingFaithful

    public var errorDescription: String? {
        switch self {
        case .nothingFaithful: "The on-device model's summary added things that weren't said, so Unfold didn't keep it."
        }
    }
}
