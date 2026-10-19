import Foundation

/// The validated result of organizing one transcript.
public struct AnalysisResult: Sendable, Equatable {
    public var passages: [Passage]
    public var themes: [EntryTheme]
    public var sectionCount: Int
    /// Sections the model declined (content guardrails). The rest still count.
    public var declinedSections: Int
}

/// Organizes one transcript: splits it into sections, asks the extractor for
/// candidates, and keeps only what holds up against the transcript.
///
/// Validation is conservative. A candidate is dropped when its quote can't be
/// found word for word, is too short or too long, overlaps one already kept,
/// or (for plans and actions) the model itself judged it hypothetical,
/// negated, a past habit, a joke, or about someone else.
public struct EntryAnalyzer {
    public let extractor: any PassageExtracting
    /// Notes why each candidate was kept or dropped; used by the evaluation.
    public var trace: ((String) -> Void)?

    public static let minimumQuoteWords = 2
    public static let minimumQuoteLetters = 8
    public static let maximumQuoteWords = 40
    public static let maximumThemes = 5
    /// How many sections' summaries are carried forward as context.
    static let summaryMemory = 3
    static let maximumSummaryCharacters = 600
    /// Times a declined or too-long section is halved before giving up on it.
    static let maximumSplitDepth = 2

    public init(extractor: any PassageExtracting) {
        self.extractor = extractor
    }

    public func analyze(_ transcript: String, existingThemes: [String]) async throws -> AnalysisResult {
        let locator = QuoteLocator(transcript)
        let sentences = await measuredSentences(in: transcript)
        let budget = max(extractor.sectionTokenBudget, 50)
        let sections = Sectioning.sections(of: sentences, budget: budget, overlapTokens: min(120, budget / 5))

        var state = RunState(existingThemes: existingThemes)
        for (index, section) in sections.enumerated() {
            try await run(
                section: section, sentences: sentences, depth: 0,
                isLast: index == sections.count - 1,
                locator: locator, state: &state
            )
        }

        let themes = state.themes
            .sorted { $0.mentions != $1.mentions ? $0.mentions > $1.mentions : $0.order < $1.order }
            .prefix(Self.maximumThemes)
            .sorted { $0.order < $1.order }
            .map(\.theme)
        return AnalysisResult(
            passages: state.passages.sorted { $0.range.location < $1.range.location },
            themes: Array(themes),
            sectionCount: sections.count,
            declinedSections: state.declined
        )
    }

    // MARK: Sections

    private struct RunState {
        var existingThemes: [String]
        var passages: [Passage] = []
        var themes: [(theme: EntryTheme, mentions: Int, order: Int)] = []
        var summaries: [String] = []
        var declined = 0

        var earlierSummary: String? {
            let joined = summaries.suffix(EntryAnalyzer.summaryMemory).joined(separator: " ")
            guard !joined.isEmpty else { return nil }
            return String(joined.suffix(EntryAnalyzer.maximumSummaryCharacters))
        }
    }

    private func run(
        section: Section, sentences: [Sentence], depth: Int, isLast: Bool,
        locator: QuoteLocator, state: inout RunState
    ) async throws {
        guard let text = locator.substring(section.range) else { return }
        let request = SectionRequest(
            text: text,
            earlierSummary: state.earlierSummary,
            existingThemes: state.existingThemes,
            wantsSummary: !isLast
        )
        let candidates: SectionCandidates?
        do {
            candidates = try await extractor.extract(request)
        } catch let error as ExtractionError where error == .declined || error == .sectionTooLong {
            candidates = nil
        }
        if let candidates {
            try await accept(candidates, in: section, sentences: sentences, locator: locator, state: &state)
            guard candidates.partlyDeclined else { return }
        }

        // Halve a declined or oversized section so one sensitive sentence
        // doesn't cost its neighbours. Overlapping results are de-duplicated.
        let halves = Self.halves(of: section, sentences: sentences)
        guard depth < Self.maximumSplitDepth, halves.count == 2 else {
            state.declined += 1
            return
        }
        for (offset, half) in halves.enumerated() {
            try await run(
                section: half, sentences: sentences, depth: depth + 1,
                isLast: isLast && offset == 1, locator: locator, state: &state
            )
        }
    }

    private func accept(
        _ candidates: SectionCandidates, in section: Section, sentences: [Sentence],
        locator: QuoteLocator, state: inout RunState
    ) async throws {
        // An observation on the same words as a proposed plan or action is
        // ambiguous, even if that proposal is later rejected: leave it unlabeled.
        let proposedPlansAndActions = candidates.passages
            .filter { $0.kind != .observation }
            .compactMap { Self.locate($0.quote, in: section, locator: locator) }

        for candidate in candidates.passages {
            let label = "\(candidate.kind.rawValue) [\(candidate.subject.rawValue), \(candidate.reality.rawValue)] \"\(candidate.quote)\""
            guard Self.isOwnAndReal(candidate) else { trace?("drop, not own or real: \(label)"); continue }
            guard let range = Self.locate(candidate.quote, in: section, locator: locator),
                  let quote = locator.substring(range)
            else { trace?("drop, quote not found: \(label)"); continue }
            guard Self.hasMeaningfulLength(quote) else { trace?("drop, length: \(label)"); continue }
            guard !state.passages.contains(where: { $0.range.overlapLength(with: range) > 0 }) else {
                trace?("drop, overlaps: \(label)"); continue
            }

            if candidate.kind == .observation,
               proposedPlansAndActions.contains(where: { $0.overlapLength(with: range) > 0 }) {
                trace?("drop, overlaps a proposed plan or action: \(label)"); continue
            }
            if candidate.kind != .observation {
                let context = Self.context(around: range, sentences: sentences, locator: locator)
                let verdict = try await verify(VerificationRequest(quote: quote, proposedKind: candidate.kind, context: context))
                if case .rejected(let answer) = verdict {
                    trace?("drop, verification said \(answer): \(label)"); continue
                }
            }
            trace?("keep: \(label)")
            state.passages.append(Passage(kind: candidate.kind, quote: quote, range: range))
        }

        for candidate in candidates.themes {
            trace?("theme: \(candidate.name) \"\(candidate.quote)\"")
            let known = state.existingThemes + state.themes.map(\.theme.name)
            guard let range = Self.locate(candidate.quote, in: section, locator: locator),
                  let quote = locator.substring(range),
                  var name = ThemeNames.resolve(candidate.name, existing: known)
            else { continue }
            if !known.contains(name), let match = try await matchTheme(name, quote: quote, existing: known) {
                trace?("theme merged: \(name) -> \(match)")
                name = match
            }
            if let index = state.themes.firstIndex(where: { ThemeNames.key($0.theme.name) == ThemeNames.key(name) }) {
                state.themes[index].mentions += 1
            } else {
                state.themes.append((EntryTheme(name: name, quote: quote, range: range), 1, state.themes.count))
            }
        }

        if let summary = candidates.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty {
            state.summaries.append(summary)
        }
    }

    /// A declined verification is treated as "no opinion" rather than a veto.
    private func verify(_ request: VerificationRequest) async throws -> Verification {
        do {
            return try await extractor.verify(request)
        } catch let error as ExtractionError where error == .declined || error == .sectionTooLong {
            trace?("verification declined: \(request.quote)")
            return .skipped
        }
    }

    /// Only an answer that names one of the existing themes is accepted.
    private func matchTheme(_ name: String, quote: String, existing: [String]) async throws -> String? {
        guard !existing.isEmpty else { return nil }
        let answer: String?
        do {
            answer = try await extractor.matchTheme(ThemeMatchRequest(name: name, quote: quote, existing: existing))
        } catch let error as ExtractionError where error == .declined || error == .sectionTooLong {
            return nil
        }
        guard let answer else { return nil }
        return existing.first { ThemeNames.key($0) == ThemeNames.key(answer) }
    }

    // MARK: Validation rules

    /// Plans and actions must be the speaker's own and really meant.
    /// Observations may be negated ("I did not sleep great") but not imagined.
    static func isOwnAndReal(_ candidate: CandidatePassage) -> Bool {
        switch candidate.kind {
        case .observation:
            candidate.reality != .hypothetical && candidate.reality != .joking
        case .intention, .commitment, .reportedAction:
            candidate.subject == .speaker && candidate.reality == .real
        }
    }

    static func hasMeaningfulLength(_ quote: String) -> Bool {
        let words = QuoteLocator.wordCount(quote)
        let letters = quote.filter(\.isLetter).count
        return words >= minimumQuoteWords && words <= maximumQuoteWords && letters >= minimumQuoteLetters
    }

    /// Prefers an occurrence inside the section the quote came from.
    static func locate(_ quote: String, in section: Section, locator: QuoteLocator) -> QuoteRange? {
        guard let range = locator.locate(quote, near: section.range.location) else { return nil }
        return range
    }

    // MARK: Helpers

    private func measuredSentences(in transcript: String) async -> [Sentence] {
        let budget = max(extractor.sectionTokenBudget, 50)
        let locator = QuoteLocator(transcript)
        var result: [Sentence] = []
        for range in Sectioning.sentenceRanges(in: transcript) {
            guard let text = locator.substring(range) else { continue }
            let tokens = await extractor.tokenCount(for: text)
            if tokens <= budget {
                result.append(Sentence(range: range, tokens: tokens))
                continue
            }
            // A run-on sentence: cut it into word runs that fit.
            let words = QuoteLocator.wordCount(text)
            let maxWords = max(1, words * budget / max(tokens, 1) * 3 / 4)
            for piece in Sectioning.splitOversized(range, in: transcript, maxWords: maxWords) {
                guard let pieceText = locator.substring(piece) else { continue }
                result.append(Sentence(range: piece, tokens: await extractor.tokenCount(for: pieceText)))
            }
        }
        return result
    }

    static func halves(of section: Section, sentences: [Sentence]) -> [Section] {
        let inside = sentences.filter { $0.range.location >= section.range.location && $0.range.end <= section.range.end }
        guard inside.count >= 2 else { return [] }
        let middle = inside.count / 2
        func span(_ part: ArraySlice<Sentence>) -> Section {
            let first = part.first!.range, last = part.last!.range
            return Section(range: QuoteRange(location: first.location, length: last.end - first.location))
        }
        return [span(inside[..<middle]), span(inside[middle...])]
    }

    /// The sentence holding the quote plus one on each side.
    static func context(around range: QuoteRange, sentences: [Sentence], locator: QuoteLocator) -> String {
        guard let index = sentences.firstIndex(where: { $0.range.end > range.location }) else {
            return locator.substring(range) ?? ""
        }
        let lower = max(0, index - 1)
        let upperIndex = sentences.lastIndex(where: { $0.range.location < range.end }) ?? index
        let upper = min(sentences.count - 1, upperIndex + 1)
        let span = QuoteRange(
            location: sentences[lower].range.location,
            length: sentences[upper].range.end - sentences[lower].range.location
        )
        return locator.substring(span) ?? ""
    }
}
