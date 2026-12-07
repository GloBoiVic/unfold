import Foundation
@testable import UnfoldKit

// Research prototype for issue #50. Not used by the app.

/// One searchable piece of a transcript: whole sentences in the person's own
/// words, located by range so the transcript itself is never copied or changed.
struct IndexedPassage: Hashable, Sendable {
    /// `<entry>@<location>+<length>`. The same transcript always gives the
    /// same IDs, so a rebuild reproduces them; a changed transcript gives new ones.
    let id: String
    let entry: String
    /// The passage, in the transcript's UTF-16 units (like quotes and word timings).
    let range: QuoteRange
    /// The passage plus one sentence either side, for showing it in context.
    let context: QuoteRange
    /// When the passage was spoken, from the word timings. Nil for entries
    /// transcribed before timings existed.
    let audioStart: TimeInterval?
    let audioEnd: TimeInterval?
    /// What the passage was cut from (`Fingerprint`), so `PassageResolver`
    /// can refuse it once the transcript or timings change.
    let textFingerprint: String
    let timingFingerprint: String

    static func id(entry: String, range: QuoteRange) -> String { "\(entry)@\(range.location)+\(range.length)" }
}

enum PassageChunker {
    /// Consecutive whole sentences of up to `maxWords` words, in order, with no
    /// overlap. A sentence longer than that (transcripts with little
    /// punctuation) is split into word runs. `Int.max` gives one passage per entry.
    static func passages(entry: String, transcript: String, timings: [WordTiming], maxWords: Int) -> [IndexedPassage] {
        let sentences = Sectioning.sentenceRanges(in: transcript)
            .flatMap { maxWords == .max ? [$0] : Sectioning.splitOversized($0, in: transcript, maxWords: maxWords) }
        let locator = QuoteLocator(transcript)
        let counts = sentences.map { QuoteLocator.wordCount(locator.substring($0) ?? "") }

        var groups: [Range<Int>] = []
        var start = 0
        var words = 0
        for index in sentences.indices {
            if index > start, words + counts[index] > maxWords {
                groups.append(start..<index)
                start = index
                words = 0
            }
            words += counts[index]
        }
        if start < sentences.count { groups.append(start..<sentences.count) }

        let timeline = WordTimeline(timings)
        let textFingerprint = Fingerprint.text(transcript)
        let timingFingerprint = Fingerprint.timings(timings)
        return groups.map { group in
            let range = span(sentences[group.lowerBound], sentences[group.upperBound - 1])
            let context = span(sentences[max(0, group.lowerBound - 1)], sentences[min(sentences.count - 1, group.upperBound)])
            let spoken = timeline.words.filter { $0.range.location >= range.location && $0.range.end <= range.end }
            return IndexedPassage(
                id: IndexedPassage.id(entry: entry, range: range),
                entry: entry,
                range: range,
                context: context,
                audioStart: spoken.first?.start,
                audioEnd: spoken.last?.end,
                textFingerprint: textFingerprint,
                timingFingerprint: timingFingerprint
            )
        }
    }

    private static func span(_ first: QuoteRange, _ last: QuoteRange) -> QuoteRange {
        QuoteRange(location: first.location, length: last.end - first.location)
    }
}
