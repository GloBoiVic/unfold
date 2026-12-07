import CryptoKit
import Foundation
@testable import UnfoldKit

// Research prototype for issue #50. Not used by the app.

/// Fingerprints of what a passage was cut from. A passage or quote remembers
/// them, so it can tell later whether the transcript or its timings changed.
/// A fingerprint isn't encryption: someone holding one could test guesses of
/// a short quote against it, so stored fingerprints get the journal's protection.
enum Fingerprint {
    static func text(_ transcript: String) -> String { hash(Data(transcript.utf8)) }

    /// The quoted words, so a citation can check them without keeping them.
    static func quote(_ text: String) -> String { hash(Data("quote|".utf8) + Data(text.utf8)) }

    static func timings(_ timings: [WordTiming]) -> String {
        var data = Data()
        for word in timings { data.append(Data("\(word.range.location),\(word.range.length),\(word.start),\(word.end)|".utf8)) }
        return hash(data)
    }

    private static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// A quote built on a passage, as #51 or #52 would keep it: where it is and
/// a fingerprint of what it said when it was made. It holds no words; the
/// resolver reads them from the transcript.
struct Citation: Hashable, Sendable {
    let entry: String
    let range: QuoteRange
    let quoteFingerprint: String
    let textFingerprint: String
    let timingFingerprint: String

    /// The whole passage as a quote; nil unless the passage is current.
    init?(passage: IndexedPassage, in entry: IndexableEntry) {
        guard case .current = PassageResolver.resolve(passage, in: entry) else { return nil }
        self.init(range: passage.range, in: entry)
    }

    /// The words at `range` in the entry as it is now.
    init?(range: QuoteRange, in entry: IndexableEntry) {
        guard let text = QuoteLocator(entry.transcript).substring(range) else { return nil }
        self.init(entry: entry.id, range: range, quoteFingerprint: Fingerprint.quote(text), textFingerprint: entry.textFingerprint, timingFingerprint: entry.timingFingerprint)
    }

    init(entry: String, range: QuoteRange, quoteFingerprint: String, textFingerprint: String, timingFingerprint: String) {
        self.entry = entry
        self.range = range
        self.quoteFingerprint = quoteFingerprint
        self.textFingerprint = textFingerprint
        self.timingFingerprint = timingFingerprint
    }
}

enum Resolution: Equatable, Sendable {
    /// Still exactly the person's words: safe to show and play. `context` is
    /// the text with a sentence either side, for showing it in place.
    case current(text: String, context: String, range: QuoteRange, audioStart: TimeInterval?, audioEnd: TimeInterval?)
    /// The entry exists but changed since the reference was made. Show nothing from the reference.
    case stale(StaleReason)
    /// The entry was deleted, or the reference doesn't point at real text.
    case missing
}

enum StaleReason: Equatable, Sendable {
    /// The transcript's words changed (re-transcription).
    case retranscribed
    /// The words are the same but their timings changed, so the audio times are wrong.
    case retimed
    /// The words at the quote's range aren't the ones it was made from.
    case quoteMismatch
}

/// The only way to turn a passage or citation into words to show: checks it
/// against the entry as it is now (nil if deleted). Search results and stored
/// citations carry ranges and fingerprints, never text of their own; the
/// words, and the context around them, come only from `.current`, so
/// nothing downstream can show a quote that no longer matches the transcript.
enum PassageResolver {
    static func resolve(_ passage: IndexedPassage, in entry: IndexableEntry?) -> Resolution {
        guard IndexedPassage.id(entry: passage.entry, range: passage.range) == passage.id else { return .missing }
        return resolve(entry: passage.entry, range: passage.range, context: passage.context, quoteFingerprint: nil, textFingerprint: passage.textFingerprint, timingFingerprint: passage.timingFingerprint, in: entry)
    }

    /// A passage known only by its ID (`<entry>@<location>+<length>`), with the fingerprints stored beside it.
    static func resolve(passageID: String, textFingerprint: String, timingFingerprint: String, in entry: IndexableEntry?) -> Resolution {
        guard let (id, range) = parse(passageID) else { return .missing }
        return resolve(entry: id, range: range, context: nil, quoteFingerprint: nil, textFingerprint: textFingerprint, timingFingerprint: timingFingerprint, in: entry)
    }

    static func resolve(_ citation: Citation, in entry: IndexableEntry?) -> Resolution {
        resolve(entry: citation.entry, range: citation.range, context: nil, quoteFingerprint: citation.quoteFingerprint, textFingerprint: citation.textFingerprint, timingFingerprint: citation.timingFingerprint, in: entry)
    }

    private static func resolve(entry id: String, range: QuoteRange, context: QuoteRange?, quoteFingerprint: String?, textFingerprint: String, timingFingerprint: String, in entry: IndexableEntry?) -> Resolution {
        guard let entry, entry.id == id else { return .missing }
        guard Fingerprint.text(entry.transcript) == textFingerprint else { return .stale(.retranscribed) }
        let locator = QuoteLocator(entry.transcript)
        guard let text = locator.substring(range) else { return .missing }
        if let quoteFingerprint, quoteFingerprint != Fingerprint.quote(text) { return .stale(.quoteMismatch) }
        guard Fingerprint.timings(entry.timings) == timingFingerprint else { return .stale(.retimed) }
        let around = context.flatMap { $0.location <= range.location && $0.end >= range.end ? locator.substring($0) : nil }
            ?? locator.substring(contextRange(around: range, in: entry.transcript)) ?? text
        let spoken = entry.timings.filter { $0.range.location >= range.location && $0.range.end <= range.end }
        return .current(text: text, context: around, range: range, audioStart: spoken.first?.start, audioEnd: spoken.last?.end)
    }

    /// The sentences the range touches, plus one either side.
    static func contextRange(around range: QuoteRange, in transcript: String) -> QuoteRange {
        let sentences = Sectioning.sentenceRanges(in: transcript)
        guard let first = sentences.firstIndex(where: { $0.end > range.location }),
              let last = sentences.lastIndex(where: { $0.location < range.end }) else { return range }
        let start = sentences[max(0, first - 1)].location
        let end = sentences[min(sentences.count - 1, last + 1)].end
        return QuoteRange(location: min(start, range.location), length: max(end, range.end) - min(start, range.location))
    }

    static func parse(_ passageID: String) -> (String, QuoteRange)? {
        guard let at = passageID.lastIndex(of: "@") else { return nil }
        let parts = passageID[passageID.index(after: at)...].split(separator: "+")
        guard parts.count == 2, let location = Int(parts[0]), let length = Int(parts[1]), location >= 0, length > 0 else { return nil }
        return (String(passageID[..<at]), QuoteRange(location: location, length: length))
    }
}
