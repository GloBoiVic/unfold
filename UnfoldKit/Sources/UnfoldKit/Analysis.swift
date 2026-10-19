import Foundation

/// What a labeled passage is. Raw values match the test journal's answer key.
nonisolated public enum PassageKind: String, Codable, Sendable, CaseIterable {
    /// Something experienced, noticed or considered.
    case observation
    /// Something the speaker might want to do.
    case intention
    /// Something the speaker has decided to do.
    case commitment
    /// Something the speaker says they have actually done.
    case reportedAction
}

/// A labeled passage, always tied to an exact range of the transcript.
nonisolated public struct Passage: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var kind: PassageKind
    /// Exactly the transcript text at `range`.
    public var quote: String
    public var range: QuoteRange

    public init(id: UUID = UUID(), kind: PassageKind, quote: String, range: QuoteRange) {
        self.id = id
        self.kind = kind
        self.quote = quote
        self.range = range
    }
}

/// A subject that emerges in an entry, with the quote that shows it.
nonisolated public struct EntryTheme: Codable, Hashable, Sendable {
    public var name: String
    public var quote: String
    public var range: QuoteRange

    public init(name: String, quote: String, range: QuoteRange) {
        self.name = name
        self.quote = quote
        self.range = range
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

/// Where an entry is in the organizing step, which runs after transcription.
nonisolated public enum AnalysisStatus: String, Codable, Sendable, CaseIterable {
    /// Waiting to be organized once a transcript exists.
    case pending
    case analyzing
    case analyzed
    /// Automatic attempts failed; `analysisFailureReason` says why.
    case failed
    /// The on-device model is off, still downloading, or not supported here.
    case waitingForModel
}

// MARK: Extractor contract

/// Whether the on-device model can run right now.
nonisolated public enum ModelAvailability: Equatable, Sendable {
    case available
    /// A plain-language reason, shown to the person.
    case unavailable(String)
}

/// One section of a transcript, sent to the model on its own.
nonisolated public struct SectionRequest: Sendable, Equatable {
    public var text: String
    /// Short summary of earlier sections of the same entry, for context only.
    public var earlierSummary: String?
    /// Theme names already used in the journal, most frequent first.
    public var existingThemes: [String]
    /// Whether a summary of this section is needed for the next one.
    public var wantsSummary: Bool

    public init(text: String, earlierSummary: String?, existingThemes: [String], wantsSummary: Bool) {
        self.text = text
        self.earlierSummary = earlierSummary
        self.existingThemes = existingThemes
        self.wantsSummary = wantsSummary
    }
}

/// Who a candidate passage is about, as judged by the model.
nonisolated public enum CandidateSubject: String, Sendable, Codable {
    case speaker
    case someoneElse
}

/// Whether a candidate passage really happened or is planned, as judged by the model.
nonisolated public enum CandidateReality: String, Sendable, Codable {
    case real
    case hypothetical
    case negated
    case pastHabit
    case joking
}

/// What the model proposed before validation. Nothing here is trusted yet.
nonisolated public struct CandidatePassage: Sendable, Equatable {
    public var quote: String
    public var kind: PassageKind
    public var subject: CandidateSubject
    public var reality: CandidateReality

    public init(quote: String, kind: PassageKind, subject: CandidateSubject = .speaker, reality: CandidateReality = .real) {
        self.quote = quote
        self.kind = kind
        self.subject = subject
        self.reality = reality
    }
}

nonisolated public struct CandidateTheme: Sendable, Equatable {
    public var name: String
    public var quote: String

    public init(name: String, quote: String) {
        self.name = name
        self.quote = quote
    }
}

nonisolated public struct SectionCandidates: Sendable, Equatable {
    public var passages: [CandidatePassage]
    public var themes: [CandidateTheme]
    public var summary: String?
    /// Some requests for this section were declined by content guardrails.
    public var partlyDeclined: Bool

    public init(passages: [CandidatePassage] = [], themes: [CandidateTheme] = [], summary: String? = nil, partlyDeclined: Bool = false) {
        self.passages = passages
        self.themes = themes
        self.summary = summary
        self.partlyDeclined = partlyDeclined
    }
}

/// A narrow second opinion on one candidate, with the sentences around it.
nonisolated public struct VerificationRequest: Sendable, Equatable {
    public var quote: String
    public var proposedKind: PassageKind
    public var context: String

    public init(quote: String, proposedKind: PassageKind, context: String) {
        self.quote = quote
        self.proposedKind = proposedKind
        self.context = context
    }
}

nonisolated public enum Verification: Sendable, Equatable {
    case confirmed
    /// With the model's answer, for the evaluation's trace.
    case rejected(String)
    case skipped
}

/// Asks whether a new theme name is the same subject as an existing one.
nonisolated public struct ThemeMatchRequest: Sendable, Equatable {
    public var name: String
    public var quote: String
    public var existing: [String]

    public init(name: String, quote: String, existing: [String]) {
        self.name = name
        self.quote = quote
        self.existing = existing
    }
}

/// Errors an extractor reports in terms the pipeline can act on.
nonisolated public enum ExtractionError: LocalizedError, Equatable {
    /// The model's safety guardrails declined this text. Retrying won't help.
    case declined
    /// The section didn't fit in the model's context. Split it and try again.
    case sectionTooLong
    /// The model went away mid-run (turned off, or assets removed).
    case modelUnavailable(String)
    /// The model is busy or the app is in the background. Try again later.
    case busy

    var isModelUnavailable: Bool {
        if case .modelUnavailable = self { true } else { false }
    }

    public var errorDescription: String? {
        switch self {
        case .declined: "The on-device model declined to process this text."
        case .sectionTooLong: "This part of the entry was too long for the on-device model."
        case .modelUnavailable(let reason): reason
        case .busy: "The on-device model is busy. Unfold will try again shortly."
        }
    }
}

/// Organizes transcript sections into labeled candidates. The real one uses
/// Apple's on-device model; tests use a fake.
public protocol PassageExtracting {
    /// Bump when prompts or rules change, so older entries are organized again.
    var analysisVersion: Int { get }
    /// How many tokens of transcript one section may hold.
    var sectionTokenBudget: Int { get }
    func availability() -> ModelAvailability
    func tokenCount(for text: String) async -> Int
    func extract(_ request: SectionRequest) async throws -> SectionCandidates
    /// Whether the model, asked narrowly, still agrees with the label.
    func verify(_ request: VerificationRequest) async throws -> Verification
    /// An existing theme name that is the same subject, or nil.
    func matchTheme(_ request: ThemeMatchRequest) async throws -> String?
}
