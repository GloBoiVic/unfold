import Foundation
import NaturalLanguage

/// A sentence of the transcript and its size in model tokens.
public struct Sentence: Sendable, Equatable {
    public var range: QuoteRange
    public var tokens: Int

    public init(range: QuoteRange, tokens: Int) {
        self.range = range
        self.tokens = tokens
    }
}

/// A run of consecutive sentences sent to the model together.
public struct Section: Sendable, Equatable {
    public var range: QuoteRange

    public init(range: QuoteRange) {
        self.range = range
    }
}

/// Splits long transcripts into sections that fit the model, so a long
/// recording is organized in full instead of being cut off.
public enum Sectioning {
    /// Sentence ranges, using Apple's NaturalLanguage tokenizer.
    public static func sentenceRanges(in text: String) -> [QuoteRange] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var ranges: [QuoteRange] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let trimmed = trim(range, in: text)
            if !trimmed.isEmpty { ranges.append(QuoteRange(trimmed, in: text)) }
            return true
        }
        return ranges
    }

    /// Breaks a sentence that alone exceeds the budget into word runs, for
    /// transcripts with little punctuation.
    public static func splitOversized(_ range: QuoteRange, in text: String, maxWords: Int) -> [QuoteRange] {
        guard let span = range.range(in: text) else { return [range] }
        let words = QuoteLocator.words(in: String(text[span]))
        guard words.count > maxWords, maxWords > 0 else { return [range] }
        let piece = String(text[span])
        var result: [QuoteRange] = []
        var start = 0
        while start < words.count {
            let stop = min(start + maxWords, words.count) - 1
            let local = QuoteRange(words[start].range.lowerBound..<words[stop].range.upperBound, in: piece)
            result.append(QuoteRange(location: range.location + local.location, length: local.length))
            start = stop + 1
        }
        return result
    }

    /// Groups sentences greedily up to `budget` tokens. Each new section
    /// repeats up to `overlapTokens` of the previous one's closing sentences,
    /// so a passage at a boundary is seen whole at least once.
    public static func sections(of sentences: [Sentence], budget: Int, overlapTokens: Int) -> [Section] {
        guard !sentences.isEmpty else { return [] }
        var sections: [Section] = []
        var start = 0
        while start < sentences.count {
            var end = start
            var used = sentences[start].tokens
            while end + 1 < sentences.count, used + sentences[end + 1].tokens <= budget {
                end += 1
                used += sentences[end].tokens
            }
            let first = sentences[start].range, last = sentences[end].range
            sections.append(Section(range: QuoteRange(location: first.location, length: last.end - first.location)))
            guard end + 1 < sentences.count else { break }

            // Step back over closing sentences for overlap, but always move forward.
            var next = end + 1
            var carried = 0
            while next - 1 > start, carried + sentences[next - 1].tokens <= overlapTokens {
                next -= 1
                carried += sentences[next].tokens
            }
            start = next
        }
        return sections
    }

    /// Consecutive runs of about equal tokens, at most `count` of them (fewer
    /// when there aren't enough sentences).
    public static func evenSections(of sentences: [Sentence], count: Int) -> [Section] {
        guard !sentences.isEmpty, count > 0 else { return [] }
        let total = sentences.reduce(0) { $0 + $1.tokens }
        var sections: [Section] = []
        var start = 0
        var used = 0
        for index in sentences.indices {
            used += sentences[index].tokens
            let isLast = index == sentences.count - 1
            let reachedShare = sections.count < count - 1 && used * count >= total * (sections.count + 1)
            guard isLast || reachedShare else { continue }
            let first = sentences[start].range, last = sentences[index].range
            sections.append(Section(range: QuoteRange(location: first.location, length: last.end - first.location)))
            start = index + 1
        }
        return sections
    }

    /// The section's sentences split into two runs, or none if it has only one sentence.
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

    private static func trim(_ range: Range<String.Index>, in text: String) -> Range<String.Index> {
        var lower = range.lowerBound, upper = range.upperBound
        while lower < upper, text[lower].isWhitespace { lower = text.index(after: lower) }
        while upper > lower, text[text.index(before: upper)].isWhitespace { upper = text.index(before: upper) }
        return lower..<upper
    }
}
