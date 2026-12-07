import Foundation

/// Finds a model's quote in the transcript, tolerating differences in case,
/// whitespace and punctuation, and returns the exact transcript range.
/// Quotes that can't be found word for word are rejected.
nonisolated public struct QuoteLocator: Sendable {
    struct Word: Sendable {
        let key: String
        let range: Range<String.Index>
    }

    public let text: String
    let words: [Word]

    public init(_ text: String) {
        self.text = text
        words = Self.words(in: text)
    }

    /// The transcript range for `quote`. When it occurs more than once, the
    /// occurrence closest to `near` (a UTF-16 position) wins.
    public func locate(_ quote: String, near: Int? = nil) -> QuoteRange? {
        let needle = Self.words(in: quote).map(\.key)
        guard !needle.isEmpty, needle.count <= words.count else { return nil }

        var best: QuoteRange?
        var bestDistance = Int.max
        for start in 0...(words.count - needle.count) {
            guard words[start].key == needle[0] else { continue }
            var matches = true
            for offset in 1..<needle.count where words[start + offset].key != needle[offset] {
                matches = false
                break
            }
            guard matches else { continue }
            let range = QuoteRange(words[start].range.lowerBound..<words[start + needle.count - 1].range.upperBound, in: text)
            guard let near else { return range }
            let distance = abs(range.location - near)
            if distance < bestDistance {
                best = range
                bestDistance = distance
            }
        }
        return best
    }

    public func substring(_ range: QuoteRange) -> String? {
        range.range(in: text).map { String(text[$0]) }
    }

    /// Number of words in `text`, counted the same way quotes are matched.
    public static func wordCount(_ text: String) -> Int {
        words(in: text).count
    }

    /// Letters and digits only, lowercased, accents folded. Apostrophes are
    /// dropped inside a word so "landlord's" and "landlords" both match.
    static func words(in text: String) -> [Word] {
        var result: [Word] = []
        var key = ""
        var start: String.Index?
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if character.isLetter || character.isNumber {
                if start == nil { start = index }
                key += String(character)
            } else if Self.apostrophes.contains(character), start != nil,
                      next < text.endIndex, text[next].isLetter {
                // Skip the apostrophe but keep the word going.
            } else if let wordStart = start {
                result.append(Word(key: Self.fold(key), range: wordStart..<index))
                key = ""
                start = nil
            }
            index = next
        }
        if let wordStart = start {
            result.append(Word(key: Self.fold(key), range: wordStart..<text.endIndex))
        }
        return result
    }

    private static let apostrophes: Set<Character> = ["'", "\u{2019}", "\u{2018}", "\u{02BC}"]

    private static func fold(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
    }
}
