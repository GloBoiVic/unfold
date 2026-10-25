import Foundation
import FoundationModels

/// Asks Apple's on-device language model for a short summary. Uses only the
/// system model on this device; there is no cloud model and no fallback.
/// `EntrySummarizer` checks what this returns before it is kept.
public struct FoundationModelsSummarizer: Summarizing {
    public let summaryVersion = 2
    let model: SystemLanguageModel

    /// Same model and guardrails as organizing: summarizing a person's own
    /// text is the transformation Apple's permissive setting is meant for.
    public init() {
        model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
    }

    /// Room left for transcript after instructions and the answer. Most
    /// entries, even ten-minute ones, fit in one request.
    public var sectionTokenBudget: Int {
        max(400, min(2_500, model.contextSize - 1_500))
    }

    public func availability() -> ModelAvailability {
        FoundationModelsExtractor.availability(of: model, purpose: "summarize entries")
    }

    public func tokenCount(for text: String) async -> Int {
        if #available(iOS 26.4, macOS 26.4, *), let count = try? await model.tokenCount(for: text) {
            return count
        }
        return text.utf16.count / 3 + 1
    }

    /// Plain text, not guided generation: Apple applies the permissive
    /// guardrails only to text answers, and guided requests declined about
    /// half the parts of long fictional entries.
    public func summarize(_ request: SummaryRequest) async throws -> String {
        do {
            let session = LanguageModelSession(model: model, instructions: SummaryPrompts.instructions)
            return try await session.respond(to: SummaryPrompts.prompt(request), options: FoundationModelsExtractor.options).content
        } catch {
            throw FoundationModelsExtractor.translate(error)
        }
    }
}

enum SummaryPrompts {
    static let instructions = """
    You write very short summaries of a person's spoken journal entries, for them to read later. \
    Write as the speaker, in the first person ("I"), in plain everyday words.
    Pick out the main things: what happened, what the speaker did, noticed, planned or decided, and who it involved. \
    Leave out details, filler, small talk, jokes and asides.
    Keep names, days and numbers exactly as said. Keep how sure the speaker was: something they are thinking about \
    or might do is not something they decided or did. Never add anything that wasn't said.
    Don't interpret, explain, judge or give advice. Don't describe feelings beyond the speaker's own words, \
    and use no psychological language. Don't mention the recording, the journal or "the speaker".
    """

    static func prompt(_ request: SummaryRequest) -> String {
        let most = request.sentences.upperBound
        let sentences = "short \(most == 1 ? "sentence" : "sentences"), about \(most * 15) words in all"
        // A part asks for an exact count, so each part of a long note gets its share.
        let length = request.sentences.count == 1 ? "\(spelled(most)) \(sentences)" : "at most \(spelled(most)) \(sentences)"
        return switch request.kind {
        case .entry:
            "Summarize this entry in \(length).\n\nEntry:\n\(request.text)"
        case .part:
            "This is one part of a long entry. Summarize just this part in \(length).\n\nPart:\n\(request.text)"
        case .combine:
            "These are notes on each part of one long entry, in order. Write one summary of the whole entry in \(length), using only what the notes say.\n\nNotes:\n\(request.text)"
        }
    }

    private static let numbers = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    private static func spelled(_ number: Int) -> String {
        numbers.indices.contains(number) ? numbers[number] : "\(number)"
    }
}
