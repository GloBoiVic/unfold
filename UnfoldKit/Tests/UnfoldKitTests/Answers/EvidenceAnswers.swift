import Foundation
@testable import UnfoldKit

// Research prototype for issue #52. Not used by the app.
//
// An answer is built in this order, and each step can stop it:
// 1. Unfold searches (the #50 index) and packs the best passages into a
//    prompt that fits the iPhone's 4,096-token context.
// 2. Only when the person asks, the on-device model picks passages by label
//    and copies the words that answer; it may add one sentence.
// 3. Unfold resolves each label to a passage ID, checks that passage against
//    the journal as it is now, and reads the quote from the transcript. The
//    model's own text is never shown as a quote.
// 4. The sentence, if any, is checked separately and shown only as AI text.
// Whenever the model is unavailable, declines, overflows or fails, the person
// gets plain search results instead. Nothing here writes anything.

/// What the person sees, quotes first.
struct JournalAnswer: Sendable {
    enum Outcome: Equatable, Sendable {
        /// Verified quotes answer the question.
        case quoted
        /// The model found no answer in what was searched. Never "your journal doesn't say".
        case notFound
        /// No model answer; the citations are the top search results.
        case searchResults(FallbackReason)
        /// Every quote it showed has since been deleted or re-transcribed.
        case sourcesRemoved
    }

    var outcome: Outcome
    /// Verified quotes, oldest first. For search results, best first.
    var citations: [Citation]
    /// The model's sentence, shown only as AI text and only when its check passed.
    var sentence: AISentence?
    /// With "not found": the closest search results, shown as search results, not as an answer.
    var related: [Citation] = []
    /// What was searched, for "not found in the 14 passages searched" messages.
    var scope: SearchScope
    var diagnostics = AnswerDiagnostics()

    /// Whether the answer says the question wasn't answered by what was searched.
    var abstained: Bool { outcome == .notFound }

    /// The status line shown above the quotes.
    var headline: String {
        switch outcome {
        case .quoted: "In your words, from \(citations.count) \(citations.count == 1 ? "passage" : "passages")"
        case .notFound: "Not found in the \(scope.passages) \(scope.passages == 1 ? "passage" : "passages") searched (\(scope.description))."
        case .searchResults(let reason): "\(reason.message) Closest passages from search:"
        case .sourcesRemoved: "The passages this answer quoted have been deleted or changed."
        }
    }
}

enum FallbackReason: Equatable, Sendable {
    case modelUnavailable(String)
    case declined
    case contextOverflow
    case busy
    case failed(String)
    /// The model said it found an answer, but none of its quotes could be verified.
    case noVerifiedQuotes
    case searchFailed(String)

    var message: String {
        switch self {
        case .modelUnavailable(let why): why
        case .declined: "Apple's on-device model declined to answer this."
        case .contextOverflow: "Too much to read at once."
        case .busy: "The on-device model is busy."
        case .failed: "The on-device model couldn't answer."
        case .noVerifiedQuotes: "The answer couldn't be checked against your entries."
        case .searchFailed: "Search isn't available right now."
        }
    }
}

/// A quote read from the transcript, never from the model.
struct Citation: Equatable, Sendable {
    let passageID: String
    let entry: String
    let recordedAt: Date
    /// The quoted words in the transcript's UTF-16 units.
    let range: QuoteRange
    let text: String
    /// Where the quoted words are in the recording; nil without word timings.
    let audioStart: TimeInterval?
    let audioEnd: TimeInterval?
}

/// AI-written text, kept apart from the quotes and labeled as AI wherever shown.
struct AISentence: Equatable, Sendable {
    let text: String
    let label = "AI-written from the quotes above. It can be wrong; the quotes are the record."
}

struct SearchScope: Equatable, Sendable {
    var passages = 0
    var entries = 0
    var earliest: Date?
    var latest: Date?
    /// Periods the question named, which search ranked first.
    var periods: [DateInterval] = []
    var calendar = Calendar.current

    var description: String {
        guard let earliest, let latest else { return "no entries matched" }
        let format = Date.FormatStyle(locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).year()
        let span = calendar.isDate(earliest, equalTo: latest, toGranularity: .month)
            ? earliest.formatted(format) : "\(earliest.formatted(format)) to \(latest.formatted(format))"
        let entries = "\(self.entries) \(self.entries == 1 ? "entry" : "entries") recorded \(span)"
        return periods.isEmpty ? entries : entries + ", searching the period named first"
    }
}

struct AnswerDiagnostics: Sendable {
    /// Labels the model gave that weren't in its prompt.
    var inventedLabels: [String] = []
    /// Passages that no longer match the journal (deleted or re-transcribed).
    var rejectedStale: [String] = []
    /// Quotes whose words weren't in the labeled passage but were, word for word, in another one.
    var relabeled = 0
    /// Quotes whose words weren't found word for word; the whole labeled passage is cited instead.
    var widened = 0
    /// The model's sentence, as generated, and why it was withheld.
    var rawSentence: String?
    var sentenceProblems: [String] = []
    var modelSaidFound: Bool?
    /// The passages the model was shown.
    var packed: [Passage] = []
    var promptTokens = 0
    var inputTokens: Int?
    var searchSeconds = 0.0
    var packSeconds = 0.0
    var firstOutputSeconds: Double?
    var generationSeconds = 0.0
    var error: String?
}

// MARK: - Context

/// One passage as the model sees it.
struct PackedPassage: Sendable {
    /// Short label the model cites ("P3"); Unfold maps it back to the passage.
    let label: String
    let passage: Passage
    /// The exact words the model was shown, kept to detect any later change.
    let text: String
    let recordedAt: Date
}

struct AnswerContext: Sendable {
    let question: String
    let passages: [PackedPassage]
    let prompt: String
    /// Instructions, answer format and prompt, as counted by the model's tokenizer (or estimated).
    let promptTokens: Int
    let scope: SearchScope

    func passage(labeled label: String) -> PackedPassage? {
        let key = label.trimmingCharacters(in: CharacterSet(charactersIn: "[]() .:")).uppercased()
        return passages.first { $0.label == key }
    }
}

struct PackingLimits: Sendable {
    /// The iPhone's context on iOS 26 (#48). The Mac's 8,192 is not used.
    var contextTokens = 4_096
    /// Room kept for the model's reply (quotes copied out plus a sentence).
    var replyTokens = 600
    /// #50's recommendation: the top two or three passages of each of the top five entries.
    var entries = 5
    var passagesPerEntry = 3
}

/// Builds the prompt from search results without ever cutting a passage.
enum ContextPacker {
    static func pack(
        question: String,
        hits: [EntryHit],
        lookup: (String) -> IndexableEntry?,
        overheadTokens: Int,
        limits: PackingLimits,
        calendar: Calendar,
        count: (String) async -> Int
    ) async -> AnswerContext {
        let budget = limits.contextTokens - limits.replyTokens - overheadTokens
        var blocks: [(entry: IndexableEntry, passages: [Passage])] = []
        for hit in hits.prefix(limits.entries) {
            guard let entry = lookup(hit.entry) else { continue }
            let chosen = hit.passages.prefix(limits.passagesPerEntry).sorted { $0.range.location < $1.range.location }
            guard !chosen.isEmpty else { continue }
            blocks.append((entry, Array(chosen)))
        }

        // Add whole entries' passages while they fit; drop the lowest-ranked
        // passages of the entry that doesn't fit before giving up on it.
        var kept: [(entry: IndexableEntry, passages: [Passage])] = []
        var context = render(question: question, blocks: kept, calendar: calendar)
        var tokens = await count(context.prompt)
        for block in blocks {
            var passages = block.passages
            while !passages.isEmpty {
                let trial = render(question: question, blocks: kept + [(block.entry, passages)], calendar: calendar)
                let trialTokens = await count(trial.prompt)
                if trialTokens <= budget {
                    kept.append((block.entry, passages))
                    context = trial
                    tokens = trialTokens
                    break
                }
                passages.removeLast()
            }
        }

        let dates = kept.map(\.entry.recordedAt)
        let scope = SearchScope(
            passages: context.packed.count,
            entries: kept.count,
            earliest: dates.min(),
            latest: dates.max(),
            periods: DateScope.periods(in: question, calendar: calendar),
            calendar: calendar
        )
        return AnswerContext(question: question, passages: context.packed, prompt: context.prompt, promptTokens: tokens + overheadTokens, scope: scope)
    }

    /// Passages grouped under their entry's recording date, best entry first,
    /// question last. Passage text is the transcript's, unchanged.
    static func render(question: String, blocks: [(entry: IndexableEntry, passages: [Passage])], calendar: Calendar) -> (prompt: String, packed: [PackedPassage]) {
        var packed: [PackedPassage] = []
        var lines = ["Passages from the journal:"]
        let format = Date.FormatStyle(date: .complete, time: .omitted, locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: calendar.timeZone)
        for block in blocks {
            lines.append("")
            lines.append("Entry recorded \(block.entry.recordedAt.formatted(format))")
            let locator = QuoteLocator(block.entry.transcript)
            for passage in block.passages {
                let label = "P\(packed.count + 1)"
                let text = locator.substring(passage.range) ?? ""
                packed.append(PackedPassage(label: label, passage: passage, text: text, recordedAt: block.entry.recordedAt))
                lines.append("[\(label)] \(text)")
            }
        }
        if blocks.isEmpty { lines.append("(none)") }
        lines.append("")
        lines.append("Question: \(question)")
        return (lines.joined(separator: "\n"), packed)
    }
}

// MARK: - The model, behind a protocol so tests can stand in for it

enum AnswerStyle: String, Sendable, CaseIterable {
    /// The model only picks quotes and says whether they answer the question.
    case quotesOnly
    /// The same, plus one AI-written sentence.
    case quotesAndSentence
}

struct QuotePick: Equatable, Sendable {
    var label: String
    var words: String
}

struct ModelReply: Equatable, Sendable {
    var found: Bool
    var quotes: [QuotePick]
    var sentence: String?
}

struct GeneratedReply: Sendable {
    var reply: ModelReply
    var firstOutputSeconds: Double?
    var totalSeconds: Double
    /// Input tokens the model reports (iOS 27 and later).
    var inputTokens: Int?
}

protocol AnswerGenerator {
    func availability() -> ModelAvailability
    /// Tokens for instructions and the answer format of `style`.
    func overheadTokens(for style: AnswerStyle) async -> Int
    func tokenCount(_ text: String) async -> Int
    func generate(_ context: AnswerContext, style: AnswerStyle) async throws -> GeneratedReply
}

// MARK: - Checking citations against the journal

enum CitationCheck {
    case valid(entry: IndexableEntry, passage: Passage)
    case entryDeleted
    /// The passage ID no longer exists in the transcript, or its words changed.
    case stale
}

/// Resolves passage IDs against the journal as it is now.
///
/// A passage ID (`entry@location+length`) alone can't prove the words are the
/// same: a re-transcription that swaps one word for another of the same length
/// keeps the ID. So the resolver also compares the words the model was shown
/// with the transcript now. (To be replaced by #58's stale-ID resolver once it
/// lands; see docs/research/answers.md.)
struct CitationResolver {
    let maxWords: Int
    let lookup: (String) -> IndexableEntry?

    func check(_ packed: PackedPassage) -> CitationCheck {
        guard let entry = lookup(packed.passage.entry) else { return .entryDeleted }
        let current = PassageChunker.passages(entry: entry.id, transcript: entry.transcript, timings: entry.timings, maxWords: maxWords)
        guard let passage = current.first(where: { $0.id == packed.passage.id }),
              QuoteLocator(entry.transcript).substring(passage.range) == packed.text
        else { return .stale }
        return .valid(entry: entry, passage: passage)
    }

    /// Whether a quote already shown still reads the same in the journal.
    func stillValid(_ citation: Citation) -> Bool {
        guard let entry = lookup(citation.entry) else { return false }
        return QuoteLocator(entry.transcript).substring(citation.range) == citation.text
    }
}

/// Turns the model's picks into verified quotes read from the transcript.
enum QuoteVerifier {
    /// Shorter matches widen to the whole passage, so a quote is never a fragment.
    static let minimumWords = 5

    static func citations(for picks: [QuotePick], in context: AnswerContext, resolver: CitationResolver, diagnostics: inout AnswerDiagnostics) -> [Citation] {
        var result: [Citation] = []
        for pick in picks {
            guard var packed = context.passage(labeled: pick.label) else {
                diagnostics.inventedLabels.append(pick.label)
                continue
            }
            var narrowed = locate(pick.words, in: packed)
            if narrowed == nil, let other = context.passages.first(where: { locate(pick.words, in: $0) != nil }) {
                // The words are real, word for word, but in another passage: cite where they are.
                packed = other
                narrowed = locate(pick.words, in: other)
                diagnostics.relabeled += 1
            } else if narrowed == nil {
                diagnostics.widened += 1
            }
            guard case .valid(let entry, let passage) = resolver.check(packed) else {
                diagnostics.rejectedStale.append(packed.passage.id)
                continue
            }
            let range = narrowed ?? passage.range
            let locator = QuoteLocator(entry.transcript)
            guard let text = locator.substring(range) else { continue }
            let spoken = WordTimeline(entry.timings).words.filter { $0.range.location >= range.location && $0.range.end <= range.end }
            let citation = Citation(
                passageID: passage.id, entry: entry.id, recordedAt: entry.recordedAt, range: range, text: text,
                audioStart: spoken.first?.start, audioEnd: spoken.last?.end
            )
            // Two picks of the same words, or one inside another, show once.
            if let existing = result.firstIndex(where: { $0.entry == citation.entry && $0.range.location < citation.range.end && citation.range.location < $0.range.end }) {
                if citation.range.length > result[existing].range.length { result[existing] = citation }
                continue
            }
            result.append(citation)
        }
        return result
    }

    /// The model's words inside the passage, word for word, at least `minimumWords` long.
    static func locate(_ words: String, in packed: PackedPassage) -> QuoteRange? {
        guard QuoteLocator.wordCount(words) >= minimumWords else { return nil }
        let local = QuoteLocator(packed.text)
        guard let found = local.locate(words) else { return nil }
        return QuoteRange(location: packed.passage.range.location + found.location, length: found.length)
    }
}

// MARK: - Checking the sentence

/// A cheap, deterministic check of the model's sentence against its quotes:
/// every number, year, month and name in it must appear in the quoted words or
/// in the quotes' recording dates. It can't judge meaning ("quit" versus
/// "never quit"); that needs a reader or a second model pass.
enum SentenceCheck {
    static func problems(in sentence: String, citations: [Citation], calendar: Calendar) -> [String] {
        let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard QuoteLocator.wordCount(trimmed) >= 4 else { return ["too short to be an answer"] }
        var known = Set(citations.flatMap { QuoteLocator.words(in: $0.text.replacingOccurrences(of: "-", with: " ")).map(\.key) })
        for citation in citations {
            let parts = calendar.dateComponents([.year, .month, .day], from: citation.recordedAt)
            if let year = parts.year { known.insert(String(year)) }
            if let month = parts.month { known.insert(months[month - 1]) }
            if let day = parts.day { known.insert(String(day)); known.insert(ordinal(day)) }
        }
        var problems: [String] = []
        let words = QuoteLocator.words(in: trimmed.replacingOccurrences(of: "-", with: " "))
        for (index, word) in words.enumerated() {
            let original = String(trimmed.replacingOccurrences(of: "-", with: " ")[word.range])
            let key = word.key
            let isNumber = key.first?.isNumber == true || numberWords.contains(key)
            let isMonth = months.contains(key)
            // A capital mid-sentence marks a name; the first word counts unless it's an ordinary opener.
            let isName = original.first?.isUppercase == true && key != "i" && !weekdays.contains(key) && !isMonth
                && (index > 0 || !(KeywordBaseline.stopWords.contains(key) || openers.contains(key)))
            guard isNumber || isMonth || isName else { continue }
            // "Sam's" is folded to "sams"; the name itself is what must be quoted.
            let possessive = original.hasSuffix("'s") || original.hasSuffix("\u{2019}s")
            if !known.contains(key), !(possessive && known.contains(String(key.dropLast()))), !problems.contains(original) { problems.append(original) }
        }
        return problems
    }

    static func ordinal(_ day: Int) -> String {
        let suffix = (11...13).contains(day % 100) ? "th" : ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][day % 10]
        return "\(day)\(suffix)"
    }

    static let openers: Set<String> = ["you", "your", "yes", "no", "after", "before", "since", "both", "then", "once", "according", "although", "back", "last", "this", "that", "there", "nobody", "none", "not"]
    static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
    static let weekdays: Set<String> = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
    static let numberWords: Set<String> = [
        "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen",
        "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "thirty", "forty", "fifty",
        "sixty", "seventy", "eighty", "ninety", "hundred", "thousand", "first", "second", "third", "fourth", "fifth",
        "once", "twice",
    ]
}

// MARK: - Putting it together

/// Answers one question from the journal. Reads the index and the journal; writes nothing.
final class EvidenceAnswerer {
    let index: RetrievalIndex
    let reranker: (any PassageEmbedder)?
    let generator: (any AnswerGenerator)?
    let lookup: (String) -> IndexableEntry?
    var limits = PackingLimits()
    var searchOptions = SearchOptions()
    var calendar: Calendar

    init(index: RetrievalIndex, reranker: (any PassageEmbedder)?, generator: (any AnswerGenerator)?, calendar: Calendar = .current, lookup: @escaping (String) -> IndexableEntry?) {
        self.index = index
        self.reranker = reranker
        self.generator = generator
        self.calendar = calendar
        self.lookup = lookup
    }

    var resolver: CitationResolver { CitationResolver(maxWords: index.maxWords, lookup: lookup) }

    /// Search alone: what the person sees without asking the model.
    func search(_ question: String) throws -> [EntryHit] {
        try index.search(question, options: searchOptions, reranker: reranker, limit: limits.entries, calendar: calendar)
    }

    /// Runs only when the person asks for an answer.
    func answer(_ question: String, style: AnswerStyle) async -> JournalAnswer {
        let clock = ContinuousClock()
        var diagnostics = AnswerDiagnostics()
        let start = clock.now
        let hits: [EntryHit]
        do {
            hits = try search(question)
        } catch {
            diagnostics.error = error.localizedDescription
            return JournalAnswer(outcome: .searchResults(.searchFailed(error.localizedDescription)), citations: [], scope: SearchScope(), diagnostics: diagnostics)
        }
        diagnostics.searchSeconds = Self.seconds(start.duration(to: clock.now))

        let packStart = clock.now
        let overhead = await generator?.overheadTokens(for: style) ?? 0
        let context = await ContextPacker.pack(
            question: question, hits: hits, lookup: lookup, overheadTokens: overhead, limits: limits, calendar: calendar,
            count: { [generator] text in await generator?.tokenCount(text) ?? Self.estimateTokens(text) }
        )
        diagnostics.packSeconds = Self.seconds(packStart.duration(to: clock.now))
        diagnostics.promptTokens = context.promptTokens
        diagnostics.packed = context.passages.map(\.passage)

        // Nothing matched at all: no model needed to say so.
        if context.passages.isEmpty {
            return JournalAnswer(outcome: .notFound, citations: [], scope: context.scope, diagnostics: diagnostics)
        }
        guard let generator else {
            return fallback(.modelUnavailable("Answers need Apple Intelligence."), hits: hits, context: context, diagnostics: diagnostics)
        }
        if case .unavailable(let why) = generator.availability() {
            return fallback(.modelUnavailable(why), hits: hits, context: context, diagnostics: diagnostics)
        }

        let generated: GeneratedReply
        do {
            generated = try await generator.generate(context, style: style)
        } catch {
            diagnostics.error = String(describing: error)
            return fallback(Self.reason(for: error), hits: hits, context: context, diagnostics: diagnostics)
        }
        return assemble(generated, context: context, style: style, hits: hits, diagnostics: diagnostics)
    }

    /// Validates a reply. Separate from `answer` so tests can feed replies directly.
    func assemble(_ generated: GeneratedReply, context: AnswerContext, style: AnswerStyle, hits: [EntryHit], diagnostics: AnswerDiagnostics) -> JournalAnswer {
        var diagnostics = diagnostics
        diagnostics.firstOutputSeconds = generated.firstOutputSeconds
        diagnostics.generationSeconds = generated.totalSeconds
        diagnostics.inputTokens = generated.inputTokens
        diagnostics.modelSaidFound = generated.reply.found
        diagnostics.rawSentence = generated.reply.sentence

        // "Not found" shows none of the model's quotes: it sometimes attaches unrelated ones (#48).
        // The person can still read the closest search results below it.
        guard generated.reply.found else {
            let search = fallback(.noVerifiedQuotes, hits: hits, context: context, diagnostics: diagnostics)
            return JournalAnswer(outcome: .notFound, citations: [], related: search.citations, scope: context.scope, diagnostics: diagnostics)
        }
        let citations = QuoteVerifier.citations(for: generated.reply.quotes, in: context, resolver: resolver, diagnostics: &diagnostics)
            .sorted { ($0.recordedAt, $0.range.location) < ($1.recordedAt, $1.range.location) }
        guard !citations.isEmpty else {
            return fallback(.noVerifiedQuotes, hits: hits, context: context, diagnostics: diagnostics)
        }
        var sentence: AISentence?
        if style == .quotesAndSentence, let raw = generated.reply.sentence {
            diagnostics.sentenceProblems = SentenceCheck.problems(in: raw, citations: citations, calendar: calendar)
            if diagnostics.sentenceProblems.isEmpty { sentence = AISentence(text: raw.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        return JournalAnswer(outcome: .quoted, citations: citations, sentence: sentence, scope: context.scope, diagnostics: diagnostics)
    }

    /// Plain search results: the best passage of each entry searched, best first.
    func fallback(_ reason: FallbackReason, hits: [EntryHit], context: AnswerContext, diagnostics: AnswerDiagnostics) -> JournalAnswer {
        var citations: [Citation] = []
        for packed in context.passages {
            guard !citations.contains(where: { $0.entry == packed.passage.entry }),
                  let best = hits.first(where: { $0.entry == packed.passage.entry })?.passages.first,
                  let shown = context.passages.first(where: { $0.passage.id == best.id }),
                  case .valid(let entry, let passage) = resolver.check(shown)
            else { continue }
            citations.append(Citation(
                passageID: passage.id, entry: entry.id, recordedAt: entry.recordedAt, range: passage.range, text: shown.text,
                audioStart: passage.audioStart, audioEnd: passage.audioEnd
            ))
        }
        return JournalAnswer(outcome: .searchResults(reason), citations: citations, scope: context.scope, diagnostics: diagnostics)
    }

    /// Re-checks an answer still on screen after the journal changed: quotes
    /// from deleted or re-transcribed entries go, and so does the AI sentence,
    /// which may have relied on them.
    func revalidated(_ answer: JournalAnswer) -> JournalAnswer {
        var answer = answer
        let kept = answer.citations.filter(resolver.stillValid)
        guard kept.count != answer.citations.count else { return answer }
        answer.citations = kept
        answer.sentence = nil
        if kept.isEmpty, answer.outcome == .quoted { answer.outcome = .sourcesRemoved }
        return answer
    }

    static func reason(for error: any Error) -> FallbackReason {
        switch OnDeviceModel.translate(error) {
        case ModelError.declined: .declined
        case ModelError.sectionTooLong: .contextOverflow
        case ModelError.busy: .busy
        case ModelError.modelUnavailable(let why): .modelUnavailable(why)
        // Unknown types (#48 saw a non-public GenerativeError for overflow) still fall back.
        default: .failed(String(describing: error))
        }
    }

    /// The summarizer's estimate, for iOS before 26.4 and for tests.
    static func estimateTokens(_ text: String) -> Int { text.utf16.count / 3 + 1 }

    static func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }
}
