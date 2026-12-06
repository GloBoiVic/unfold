import Foundation
@testable import UnfoldKit

/// The simplest reasonable search: whole entries ranked by BM25 over the
/// question's words, with common words dropped. No stemming, synonyms, dates
/// or meaning. It abstains only when no question word appears anywhere.
/// This is the bar later approaches (#50) have to beat.
struct KeywordBaseline: Sendable {
    struct Posting: Codable, Sendable {
        let entry: Int
        let count: Int
    }

    let ids: [String]
    let lengths: [Int]
    let averageLength: Double
    let postings: [String: [Posting]]

    static let k1 = 1.2
    static let b = 0.75

    init(entries: [BenchmarkJournal.Entry]) {
        var postings: [String: [Posting]] = [:]
        var lengths: [Int] = []
        for (index, entry) in entries.enumerated() {
            let words = QuoteLocator.words(in: entry.transcript).map(\.key)
            lengths.append(words.count)
            var counts: [String: Int] = [:]
            for word in words where !Self.stopWords.contains(word) { counts[word, default: 0] += 1 }
            for (word, count) in counts { postings[word, default: []].append(Posting(entry: index, count: count)) }
        }
        ids = entries.map(\.id)
        self.lengths = lengths
        averageLength = lengths.isEmpty ? 0 : Double(lengths.reduce(0, +)) / Double(lengths.count)
        self.postings = postings
    }

    /// Entry IDs, best first, at most `limit`. Empty when nothing matches.
    func search(_ query: String, limit: Int = 10) -> [String] {
        let terms = Set(QuoteLocator.words(in: query).map(\.key)).subtracting(Self.stopWords)
        var scores: [Int: Double] = [:]
        let total = Double(ids.count)
        for term in terms {
            guard let list = postings[term] else { continue }
            let idf = log(1 + (total - Double(list.count) + 0.5) / (Double(list.count) + 0.5))
            for posting in list {
                let tf = Double(posting.count)
                let norm = Self.k1 * (1 - Self.b + Self.b * Double(lengths[posting.entry]) / averageLength)
                scores[posting.entry, default: 0] += idf * tf * (Self.k1 + 1) / (tf + norm)
            }
        }
        return scores.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .map { ids[$0.key] }
    }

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
}
