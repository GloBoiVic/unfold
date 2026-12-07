import CryptoKit
import Foundation
@testable import UnfoldKit

// Research prototype for issue #50. Not used by the app.

/// Fingerprints of what a passage was cut from. A passage or quote remembers
/// both, so it can tell later whether the transcript or its timings changed.
enum Fingerprint {
    static func text(_ transcript: String) -> String { hash(Data(transcript.utf8)) }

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
/// what it said when it was made.
struct Citation: Hashable, Sendable {
    let entry: String
    let range: QuoteRange
    let quote: String
    let textFingerprint: String
    let timingFingerprint: String

    /// The whole passage as a quote.
    init?(passage: IndexedPassage, in entry: IndexableEntry) {
        guard let text = QuoteLocator(entry.transcript).substring(passage.range) else { return nil }
        self.init(entry: passage.entry, range: passage.range, quote: text, textFingerprint: passage.textFingerprint, timingFingerprint: passage.timingFingerprint)
    }

    init(entry: String, range: QuoteRange, quote: String, textFingerprint: String, timingFingerprint: String) {
        self.entry = entry
        self.range = range
        self.quote = quote
        self.textFingerprint = textFingerprint
        self.timingFingerprint = timingFingerprint
    }
}

enum Resolution: Equatable, Sendable {
    /// Still exactly the person's words: safe to show and play.
    case current(text: String, range: QuoteRange, audioStart: TimeInterval?, audioEnd: TimeInterval?)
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
    /// The quote isn't the text at its range.
    case quoteMismatch
}

/// The only way to turn a passage or citation into words to show: checks it
/// against the entry as it is now (nil if deleted). Search results and stored
/// citations carry ranges and fingerprints, never text of their own, so
/// nothing downstream can show a quote that no longer matches the transcript.
enum PassageResolver {
    static func resolve(_ passage: IndexedPassage, in entry: IndexableEntry?) -> Resolution {
        guard IndexedPassage.id(entry: passage.entry, range: passage.range) == passage.id else { return .missing }
        return resolve(entry: passage.entry, range: passage.range, quote: nil, textFingerprint: passage.textFingerprint, timingFingerprint: passage.timingFingerprint, in: entry)
    }

    /// A passage known only by its ID (`<entry>@<location>+<length>`), with the fingerprints stored beside it.
    static func resolve(passageID: String, textFingerprint: String, timingFingerprint: String, in entry: IndexableEntry?) -> Resolution {
        guard let (id, range) = parse(passageID) else { return .missing }
        return resolve(entry: id, range: range, quote: nil, textFingerprint: textFingerprint, timingFingerprint: timingFingerprint, in: entry)
    }

    static func resolve(_ citation: Citation, in entry: IndexableEntry?) -> Resolution {
        resolve(entry: citation.entry, range: citation.range, quote: citation.quote, textFingerprint: citation.textFingerprint, timingFingerprint: citation.timingFingerprint, in: entry)
    }

    private static func resolve(entry id: String, range: QuoteRange, quote: String?, textFingerprint: String, timingFingerprint: String, in entry: IndexableEntry?) -> Resolution {
        guard let entry, entry.id == id else { return .missing }
        guard Fingerprint.text(entry.transcript) == textFingerprint else { return .stale(.retranscribed) }
        guard let text = QuoteLocator(entry.transcript).substring(range) else { return .missing }
        if let quote, quote != text { return .stale(.quoteMismatch) }
        guard Fingerprint.timings(entry.timings) == timingFingerprint else { return .stale(.retimed) }
        let spoken = entry.timings.filter { $0.range.location >= range.location && $0.range.end <= range.end }
        return .current(text: text, range: range, audioStart: spoken.first?.start, audioEnd: spoken.last?.end)
    }

    static func parse(_ passageID: String) -> (String, QuoteRange)? {
        guard let at = passageID.lastIndex(of: "@") else { return nil }
        let parts = passageID[passageID.index(after: at)...].split(separator: "+")
        guard parts.count == 2, let location = Int(parts[0]), let length = Int(parts[1]), location >= 0, length > 0 else { return nil }
        return (String(passageID[..<at]), QuoteRange(location: location, length: length))
    }
}
