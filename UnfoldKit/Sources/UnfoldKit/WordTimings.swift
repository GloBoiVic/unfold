import CoreMedia
import Foundation
import Speech

/// When one transcript word was spoken. `range` is in the transcript's
/// UTF-16 units, so the plain text never changes.
nonisolated public struct WordTiming: Codable, Hashable, Sendable {
    public var range: QuoteRange
    public var start: TimeInterval
    public var end: TimeInterval

    public init(range: QuoteRange, start: TimeInterval, end: TimeInterval) {
        self.range = range
        self.start = start
        self.end = end
    }
}

/// What the speech model heard: the plain transcript and when each word was said.
public struct TranscriptionResult: Sendable, Equatable {
    public var text: String
    public var words: [WordTiming]

    public init(text: String, words: [WordTiming] = []) {
        self.text = text
        self.words = words
    }

    /// Builds the result from the speech model's text, whose runs carry
    /// audio time ranges. The text is trimmed exactly as before timings existed.
    public init(transcribed: AttributedString) {
        let full = String(transcribed.characters)
        var spans: [TimedSpan] = []
        var offset = 0
        for run in transcribed.runs {
            let length = String(transcribed.characters[run.range]).utf16.count
            if let time = run.audioTimeRange, time.start.isNumeric, time.end.isNumeric {
                spans.append(TimedSpan(location: offset, length: length, start: time.start.seconds, end: time.end.seconds))
            }
            offset += length
        }

        let text = full.trimmingCharacters(in: .whitespacesAndNewlines)
        var leading = 0
        for scalar in full.unicodeScalars {
            guard CharacterSet.whitespacesAndNewlines.contains(scalar) else { break }
            leading += scalar.utf16.count
        }
        let shifted = spans.map { TimedSpan(location: $0.location - leading, length: $0.length, start: $0.start, end: $0.end) }
        self.init(text: text, words: Self.align(text, spans: shifted))
    }

    struct TimedSpan {
        var location: Int
        var length: Int
        var start: TimeInterval
        var end: TimeInterval
        var endLocation: Int { location + length }
    }

    /// One timing per transcript word, matched by position. Words are found
    /// the same way quotes are, so marks never include spaces or punctuation.
    /// Words the model gave no time for are left out.
    static func align(_ text: String, spans: [TimedSpan]) -> [WordTiming] {
        var result: [WordTiming] = []
        var first = 0
        for word in QuoteLocator.words(in: text) {
            let range = QuoteRange(word.range, in: text)
            while first < spans.count, spans[first].endLocation <= range.location { first += 1 }
            var start = TimeInterval.infinity, end = -TimeInterval.infinity
            var index = first
            while index < spans.count, spans[index].location < range.end {
                if spans[index].endLocation > range.location {
                    start = min(start, spans[index].start)
                    end = max(end, spans[index].end)
                }
                index += 1
            }
            guard start.isFinite else { continue }
            // Lookup needs start times in order; the model's are, but be safe.
            start = max(start, result.last?.start ?? 0)
            result.append(WordTiming(range: range, start: rounded(start), end: rounded(max(end, start))))
        }
        return result
    }

    private static func rounded(_ seconds: TimeInterval) -> TimeInterval {
        (seconds * 1000).rounded() / 1000
    }
}

/// Finds the word being spoken during playback, and the word under a tap.
nonisolated public struct WordTimeline: Sendable, Equatable {
    public let words: [WordTiming]

    public init(_ words: [WordTiming]) {
        self.words = words
    }

    public var isEmpty: Bool { words.isEmpty }

    /// The last word that has started by `time`. It stays marked through
    /// pauses until the next word begins, so the eye doesn't lose its place.
    /// Nil before the first word and once the last word has ended.
    public func wordIndex(at time: TimeInterval) -> Int? {
        guard let index = lastIndex(where: { $0.start <= time }) else { return nil }
        if index == words.count - 1, time > words[index].end { return nil }
        return index
    }

    /// The word containing a UTF-16 position in the transcript, or nil
    /// between words.
    public func wordIndex(atOffset offset: Int) -> Int? {
        guard let index = lastIndex(where: { $0.range.location <= offset }),
              offset <= words[index].range.end else { return nil }
        return index
    }

    /// Binary search; `isBefore` must be true for a prefix of `words`.
    private func lastIndex(where isBefore: (WordTiming) -> Bool) -> Int? {
        var low = 0, high = words.count
        while low < high {
            let mid = (low + high) / 2
            if isBefore(words[mid]) { low = mid + 1 } else { high = mid }
        }
        return low == 0 ? nil : low - 1
    }
}

/// A span of the transcript in UTF-16 units, so it survives storage and maps
/// directly onto `NSRange` and `AttributedString` for highlighting.
nonisolated public struct QuoteRange: Codable, Hashable, Sendable {
    public var location: Int
    public var length: Int

    public init(location: Int, length: Int) {
        self.location = location
        self.length = length
    }

    public init(_ range: Range<String.Index>, in text: String) {
        location = text.utf16.distance(from: text.startIndex, to: range.lowerBound)
        length = text.utf16.distance(from: range.lowerBound, to: range.upperBound)
    }

    public var end: Int { location + length }

    /// The range in `text`, or nil if the text no longer has it.
    public func range(in text: String) -> Range<String.Index>? {
        let utf16 = text.utf16
        guard location >= 0, length > 0, end <= utf16.count else { return nil }
        let lower = utf16.index(utf16.startIndex, offsetBy: location)
        let upper = utf16.index(lower, offsetBy: length)
        guard let start = lower.samePosition(in: text), let stop = upper.samePosition(in: text) else { return nil }
        return start..<stop
    }

    public func overlapLength(with other: QuoteRange) -> Int {
        max(0, min(end, other.end) - max(location, other.location))
    }
}
