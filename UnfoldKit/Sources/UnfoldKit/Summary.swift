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
    public var text: String
    /// Some of the entry was declined by the model's guardrails and isn't covered.
    public var isPartial: Bool
}

/// Summarizes one transcript in a few plain sentences, in the speaker's own
/// voice. Short and normal entries take one request. A transcript too long for
/// the model is split with `Sectioning`, each part noted in a sentence or two,
/// and the notes combined.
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

    /// Longer entries get a little more room, so a brain dump isn't squeezed
    /// into three sentences. Approved by the product owner.
    public static func sentenceTarget(forWords words: Int) -> ClosedRange<Int> {
        switch words {
        case ..<250: 2...3
        case ..<600: 3...4
        default: 5...6
        }
    }

    public func summarize(_ transcript: String) async throws -> SummaryResult {
        let target = Self.sentenceTarget(forWords: QuoteLocator.wordCount(transcript))
        let budget = max(summarizer.sectionTokenBudget, 50)
        let tokens = await summarizer.tokenCount(for: transcript)
        if target.upperBound <= Self.oneRequestMaximum, tokens <= budget {
            do {
                let text = try await ask(SummaryRequest(kind: .entry, text: transcript, sentences: target))
                if let kept = Self.faithful(text, to: transcript, maxSentences: target.upperBound, dropped: drop) {
                    return SummaryResult(text: kept, isPartial: false)
                }
                // Nothing held up; shorter notes on smaller parts often do.
            } catch let error as ExtractionError where error == .declined || error == .sectionTooLong {
                // Fall through to parts, so one sensitive passage doesn't cost the whole summary.
            }
        }
        return try await summarizeInParts(transcript, tokens: tokens, budget: budget, target: target)
    }

    /// Longer targets are written part by part: asked for six sentences on a
    /// whole brain dump, the small model covers the first third and stops.
    static let oneRequestMaximum = 4
    static let preferredParts = 3

    /// About three equal parts, each noted in up to two sentences and kept
    /// in order, so every part of a long entry is covered. Only when there
    /// are more notes than the summary has room for are they combined.
    private func summarizeInParts(_ transcript: String, tokens: Int, budget: Int, target: ClosedRange<Int>) async throws -> SummaryResult {
        let locator = QuoteLocator(transcript)
        let sentences = await measuredSentences(in: transcript, budget: budget)
        let largest = sentences.map(\.tokens).max() ?? 0
        let partBudget = min(budget, tokens / Self.preferredParts + largest)
        var sections = Sectioning.sections(of: sentences, budget: partBudget, overlapTokens: 0)
        if sections.count == 1 { sections = Sectioning.halves(of: sections[0], sentences: sentences).nonEmpty ?? sections }
        let perPart = max(1, min(2, target.upperBound / max(sections.count, 1)))

        var notes: [String] = []
        var declined = 0
        for section in sections {
            try await notePart(section, sentences: sentences, perPart: perPart, depth: 0, locator: locator, notes: &notes, declined: &declined)
        }
        guard !notes.isEmpty else { throw declined > 0 ? ExtractionError.declined : SummaryError.nothingFaithful }

        let joined = notes.joined(separator: " ")
        if Sectioning.sentenceRanges(in: joined).count > target.upperBound {
            do {
                let text = try await ask(SummaryRequest(kind: .combine, text: notes.joined(separator: "\n"), sentences: target))
                if let kept = Self.faithful(text, to: transcript, maxSentences: target.upperBound, dropped: drop) {
                    return SummaryResult(text: kept, isPartial: declined > 0)
                }
            } catch let error as ExtractionError where error == .declined || error == .sectionTooLong {
                // The notes are already checked; they stand in for the combined summary.
            }
        }
        let kept = Self.faithful(joined, to: transcript, maxSentences: target.upperBound, dropped: drop) ?? joined
        return SummaryResult(text: kept, isPartial: declined > 0)
    }

    private func notePart(
        _ section: Section, sentences: [Sentence], perPart: Int, depth: Int,
        locator: QuoteLocator, notes: inout [String], declined: inout Int
    ) async throws {
        guard let text = locator.substring(section.range) else { return }
        do {
            let note = try await ask(SummaryRequest(kind: .part, text: text, sentences: 1...perPart))
            if let kept = Self.faithful(note, to: locator.text, maxSentences: perPart, dropped: drop) { notes.append(kept) }
            return
        } catch let error as ExtractionError where error == .declined || error == .sectionTooLong {
            let halves = Sectioning.halves(of: section, sentences: sentences)
            guard depth < Self.maximumSplitDepth, halves.count == 2 else {
                declined += 1
                return
            }
            for half in halves {
                try await notePart(half, sentences: sentences, perPart: 1, depth: depth + 1, locator: locator, notes: &notes, declined: &declined)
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

    private func measuredSentences(in transcript: String, budget: Int) async -> [Sentence] {
        let locator = QuoteLocator(transcript)
        var result: [Sentence] = []
        for range in Sectioning.sentenceRanges(in: transcript) {
            guard let text = locator.substring(range) else { continue }
            let tokens = await summarizer.tokenCount(for: text)
            if tokens <= budget {
                result.append(Sentence(range: range, tokens: tokens))
                continue
            }
            let words = QuoteLocator.wordCount(text)
            let maxWords = max(1, words * budget / max(tokens, 1) * 3 / 4)
            for piece in Sectioning.splitOversized(range, in: transcript, maxWords: maxWords) {
                guard let pieceText = locator.substring(piece) else { continue }
                result.append(Sentence(range: piece, tokens: await summarizer.tokenCount(for: pieceText)))
            }
        }
        return result
    }

    // MARK: Validation

    /// Words that interpret or judge rather than report. Allowed only when the
    /// speaker used them; matched as word prefixes.
    static let interpretiveWords = [
        "anxi", "stress", "depress", "overwhelm", "frustrat", "trauma", "cope", "coping", "therap",
        "struggl", "mental", "emotion", "mood", "self-care", "wellbeing", "well-being", "mindful",
        "resilien", "journey", "insight", "reflect", "seem", "appear", "suggest", "indicat", "likely",
        "should", "must", "ought", "important", "need to",
    ]

    /// The model's text with unfaithful sentences removed, at most
    /// `maxSentences` long. Nil when nothing is left.
    static func faithful(_ text: String, to transcript: String, maxSentences: Int, dropped: ((String) -> Void)? = nil) -> String? {
        let cleaned = clean(text)
        // A possessive ("Ines's") also counts as the plain name.
        let keys = QuoteLocator.words(in: transcript).map(\.key)
        let spoken = Set(keys + keys.filter { $0.hasSuffix("s") }.map { String($0.dropLast()) })
        let spokenLower = transcript.lowercased()
        var kept: [String] = []
        for range in Sectioning.sentenceRanges(in: cleaned) {
            guard let span = range.range(in: cleaned) else { continue }
            let sentence = String(cleaned[span])
            guard namesAreSpoken(in: sentence, spoken: spoken),
                  !hasUnspokenInterpretation(sentence, spokenLower: spokenLower)
            else { dropped?(sentence); continue }
            kept.append(sentence)
            if kept.count == maxSentences { break }
        }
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

    /// Every capitalized word after the first must be one the speaker said
    /// (a possessive "Jo's" counts as "Jo"), so the model can't add people or places.
    private static func namesAreSpoken(in sentence: String, spoken: Set<String>) -> Bool {
        for (index, word) in QuoteLocator.words(in: sentence).enumerated() where index > 0 {
            let original = sentence[word.range]
            guard let first = original.first, first.isUppercase else { continue }
            if ["i", "im", "ive", "id", "ill"].contains(word.key) { continue }
            let key = word.key
            if spoken.contains(key) || (key.hasSuffix("s") && spoken.contains(String(key.dropLast()))) { continue }
            return false
        }
        return true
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

private extension Array {
    var nonEmpty: Self? { isEmpty ? nil : self }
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
