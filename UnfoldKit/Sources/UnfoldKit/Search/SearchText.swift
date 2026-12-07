import Foundation

/// How search reads words: the same folding as `QuoteLocator`, with common
/// words dropped because they carry no topic.
nonisolated enum SearchText {
    /// Common English words that carry no topic, folded like `QuoteLocator` keys.
    static let stopWords: Set<String> = [
        "a", "about", "after", "again", "all", "am", "an", "and", "any", "are", "as", "at", "be", "been", "before",
        "being", "both", "but", "by", "can", "could", "did", "do", "does", "doing", "each", "else", "ever", "for",
        "from", "had", "has", "have", "having", "he", "her", "here", "him", "his", "how", "i", "if", "im", "in",
        "into", "is", "it", "its", "just", "like", "me", "more", "my", "myself", "no", "not", "now", "of", "on",
        "or", "other", "our", "out", "over", "own", "said", "same", "say", "she", "so", "some", "than", "that",
        "the", "their", "them", "then", "there", "these", "they", "this", "those", "to", "too", "um", "up",
        "very", "was", "we", "were", "what", "when", "where", "which", "while", "who", "why", "will", "with",
        "would", "you", "your",
    ]

    /// The question's words that search looks for, in order, without repeats.
    static func terms(in question: String) -> [String] {
        var seen = Set<String>()
        return QuoteLocator.words(in: question).map(\.key)
            .filter { !stopWords.contains($0) && seen.insert($0).inserted }
    }

    /// Words of `text` that match one of the question's `terms`: the same
    /// word, or another form of it ("start", "started", "starting"), for
    /// highlighting. Matches found only by meaning aren't highlighted.
    static func matches(of terms: [String], in text: String) -> [Range<String.Index>] {
        guard !terms.isEmpty else { return [] }
        let stems = terms.map(stem)
        return QuoteLocator.words(in: text).filter { word in
            let wordStem = stem(word.key)
            return stems.contains { term in
                wordStem == term
                    || (term.count >= 4 && wordStem.hasPrefix(term))
                    || (wordStem.count >= 4 && term.hasPrefix(wordStem))
            }
        }.map(\.range)
    }

    /// A rough English stem for highlighting only ("started" → "start").
    /// The index itself uses SQLite's Porter stemmer.
    private static func stem(_ word: String) -> String {
        for suffix in ["ing", "ed", "es", "s"] where word.hasSuffix(suffix) && word.count - suffix.count >= 3 {
            return String(word.dropLast(suffix.count))
        }
        return word
    }
}
