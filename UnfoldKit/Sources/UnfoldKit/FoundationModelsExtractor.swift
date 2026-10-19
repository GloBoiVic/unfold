import Foundation
import FoundationModels

/// Asks Apple's on-device language model to organize a section. Uses only the
/// system model on this device; there is no cloud model and no fallback.
/// Everything this returns is validated by `EntryAnalyzer` before it is kept.
///
/// Each section gets three short, focused requests (actions, plans, and
/// observations with themes). The small on-device model labels far more
/// accurately when it answers one narrow question at a time.
public struct FoundationModelsExtractor: PassageExtracting {
    public let analysisVersion = 1
    let model: SystemLanguageModel
    let verifies: Bool

    /// The on-device system model. Permissive guardrails are the setting
    /// Apple provides for transforming a person's own text (summarizing,
    /// tagging), which is what organizing a journal is.
    public init(verifies: Bool = true) {
        model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
        self.verifies = verifies
    }

    /// Room left for transcript after instructions, schema, context and the
    /// answer. Capped well below the window: the model labels shorter
    /// sections more carefully.
    public var sectionTokenBudget: Int {
        let window = model.contextSize
        return max(200, min(450, window - 3_000))
    }

    public func availability() -> ModelAvailability {
        switch model.availability {
        case .available:
            .available
        case .unavailable(.deviceNotEligible):
            .unavailable("This iPhone doesn't support Apple Intelligence, which Unfold uses to organize entries on device.")
        case .unavailable(.appleIntelligenceNotEnabled):
            .unavailable("Turn on Apple Intelligence in Settings so Unfold can organize entries on this iPhone.")
        case .unavailable(.modelNotReady):
            .unavailable("Apple's on-device model is still getting ready. Unfold will organize entries when it is.")
        case .unavailable:
            .unavailable("Apple's on-device model isn't available right now.")
        }
    }

    public func tokenCount(for text: String) async -> Int {
        if #available(iOS 26.4, macOS 26.4, *), let count = try? await model.tokenCount(for: text) {
            return count
        }
        // About four characters per token for English; round up to stay safe.
        return text.utf16.count / 3 + 1
    }

    public func extract(_ request: SectionRequest) async throws -> SectionCandidates {
        let prompt = Prompts.section(request)
        var result = SectionCandidates()
        var declined = 0

        // One pass tripping the guardrails must not cost the others.
        func pass<Output: Generable>(_ instructions: String, _ type: Output.Type) async throws -> Output? {
            do {
                return try await respond(instructions, prompt, type)
            } catch {
                let translated = Self.translate(error)
                if let known = translated as? ExtractionError, known == .declined {
                    declined += 1
                    return nil
                }
                throw translated
            }
        }

        if let plans = try await pass(Prompts.plans, PlansOutput.self) {
            result.passages += plans.plans.map(\.candidate)
        }
        if let actions = try await pass(Prompts.actions, ActionsOutput.self) {
            result.passages += actions.actions.map(\.candidate)
        }
        if let notes = try await pass(Prompts.observations, ObservationsOutput.self) {
            result.passages += notes.observations.map { CandidatePassage(quote: $0.quote, kind: .observation) }
        }
        if request.wantsSummary {
            if let themes = try await pass(Prompts.themes(request), ThemesWithSummaryOutput.self) {
                result.themes = Self.grounded(themes.themes, in: request.text)
                result.summary = themes.summary
            }
        } else if let themes = try await pass(Prompts.themes(request), ThemesOutput.self) {
            result.themes = Self.grounded(themes.themes, in: request.text)
        }

        if declined == 4 { throw ExtractionError.declined }
        result.partlyDeclined = declined > 0
        return result
    }

    public func verify(_ request: VerificationRequest) async throws -> Verification {
        guard verifies else { return .skipped }
        do {
            let verdict = try await respond(Prompts.verification, Prompts.verify(request), Verdict.self).kind
            let agrees = switch request.proposedKind {
            case .reportedAction: verdict == .purposefulActionDone
            case .intention, .commitment: verdict == .ownPlanForLater
            case .observation: true
            }
            return agrees ? .confirmed : .rejected("\(verdict)")
        } catch {
            throw Self.translate(error)
        }
    }

    public func matchTheme(_ request: ThemeMatchRequest) async throws -> String? {
        guard !request.existing.isEmpty else { return nil }
        // "None" comes first: the model leans toward the first choice, and
        // not merging is the safe mistake.
        let none = "none of these"
        let schema = GenerationSchema(type: String.self, description: "The existing theme that is the same subject", anyOf: [none] + request.existing)
        do {
            let session = LanguageModelSession(model: model, instructions: Prompts.themeMatch)
            let answer = try await session.respond(to: Prompts.themeMatch(request), schema: schema, options: Self.options).content.value(String.self)
            return answer == none ? nil : answer
        } catch {
            throw Self.translate(error)
        }
    }

    /// A fresh session per request, so one answer can't sway the next.
    private func respond<Output: Generable>(_ instructions: String, _ prompt: String, _ type: Output.Type) async throws -> Output {
        let session = LanguageModelSession(model: model, instructions: instructions)
        return try await session.respond(to: prompt, generating: type, options: Self.options).content
    }

    static func grounded(_ themes: [ThemeItem], in section: String) -> [CandidateTheme] {
        let sectionWords = Set(QuoteLocator.words(in: section).map(\.key))
        return themes.compactMap { theme in
            let isExample = Prompts.exampleThemes.contains { ThemeNames.key($0) == ThemeNames.key(theme.name) }
            let mentioned = QuoteLocator.words(in: theme.name).contains { sectionWords.contains($0.key) }
            guard !isExample || mentioned else { return nil }
            return CandidateTheme(name: theme.name, quote: theme.quote)
        }
    }

    /// Greedy decoding so the same entry is organized the same way each time.
    static let options = GenerationOptions(samplingMode: .greedy)

    static func translate(_ error: any Error) -> any Error {
        if #available(iOS 27, macOS 27, *) {
            if let error = error as? LanguageModelError {
                switch error {
                case .guardrailViolation, .refusal: return ExtractionError.declined
                case .contextSizeExceeded: return ExtractionError.sectionTooLong
                case .rateLimited: return ExtractionError.busy
                default: return error
                }
            }
            if let error = error as? SystemLanguageModel.Error, case .assetsUnavailable = error {
                return ExtractionError.modelUnavailable("Apple's on-device model isn't available right now.")
            }
        }
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation, .refusal: return ExtractionError.declined
            case .exceededContextWindowSize: return ExtractionError.sectionTooLong
            case .rateLimited, .concurrentRequests: return ExtractionError.busy
            case .assetsUnavailable: return ExtractionError.modelUnavailable("Apple's on-device model isn't available right now.")
            default: return error
            }
        }
        return error
    }
}

// MARK: Prompts

enum Prompts {
    private static let preamble = """
    You read one section of a person's spoken journal. The speaker talks to themselves, \
    so "I" is the speaker. Quote the speaker's exact words: a short phrase or one sentence, copied word for word. \
    Judge by meaning, not by tense or exact phrases. Most sentences are not what you are looking for; \
    return an empty list when nothing fits.
    """

    static let actions = preamble + """


    Find things the speaker says they actually did on purpose: a task, an errand, a call or message, a purchase, \
    a repair, a workout, an appointment kept. Skip routine and incidental things like waking up, eating, \
    commuting, looking at something or saying a word.
    For each one say who did it, and whether it really happened, did not happen, was a past habit \
    ("I used to"), or is only imagined ("if I", "I'd").
    """

    static let plans = preamble + """


    Find things the speaker plans or might want to do in the future.
    For each one say whose plan it is, and its status: decided (a firm decision, a set day, "I'm doing it"), \
    considering (maybe, should, thinking about it), only imagined ("if I won", "I'd probably"), \
    or ruled out ("I'm not going to").
    """

    static let observations = preamble + """


        Find up to three clear, concrete observations: something the speaker noticed, felt in their body, \
        or found out that matters to them. Skip plans, things they did, small talk, jokes and opinions about other people.
        """

    static func themes(_ request: SectionRequest) -> String {
        var text = """
        You read one section of a person's spoken journal and name its themes: the recurring subjects \
        of the speaker's life that this section is about. A theme is one of:
        - a person, with how they relate to the speaker ("brother Sam", "neighbour Alys")
        - a project or regular activity ("kitchen renovation", "piano", "cycling")
        - an area of life ("work", "money", "health", "home", "family", "sleep", "travel")
        Name the lasting subject, not today's task: "garden", not "planting bulbs on Sunday". \
        Use one to three plain words. Never a mood, feeling, diagnosis or judgment. Never a single object, \
        a one-off event, or an abstract idea like memory, decisions, communication or waiting.
        Give one to three themes, each with exact words from the section that show it.
        """
        if !request.existingThemes.isEmpty {
            text += "\n\nThemes already in this journal: \(request.existingThemes.joined(separator: "; ")). When the section is about one of these same subjects, use that name exactly. Otherwise make a new one."
        }
        if request.wantsSummary {
            text += "\n\nThen summarize the section in one or two plain sentences."
        }
        return text
    }

    /// Names used as examples above. The model sometimes copies one; such a
    /// theme is kept only if the section really mentions it.
    static let exampleThemes = ["brother Sam", "neighbour Alys", "kitchen renovation", "piano", "cycling", "garden", "travel"]

    static let themeMatch = """
    A personal journal tags entries with themes. Decide whether a new theme is the same subject as one \
    of the journal's existing themes, so the journal uses one name for it. The same subject means the same \
    person, the same project or activity, or the same area of life, even if worded differently \
    ("the allotment" and "growing vegetables"). Related but different subjects are not the same \
    ("brother Sam" and "family" are different). When unsure, answer none of these.
    """

    static func themeMatch(_ request: ThemeMatchRequest) -> String {
        """
        Existing themes: \(request.existing.joined(separator: "; "))

        New theme: \(request.name)
        Shown by: "\(request.quote)"
        """
    }

    static func section(_ request: SectionRequest) -> String {
        var parts: [String] = []
        if let summary = request.earlierSummary {
            parts.append("Earlier in this entry (context only, do not quote it): \(summary)")
        }
        parts.append("Section:\n\(request.text)")
        return parts.joined(separator: "\n\n")
    }

    static let verification = """
    You check one phrase from a person's spoken journal. The speaker talks to themselves, so "I" is the speaker. \
    Read the context and say what the phrase is from the speaker's point of view.
    """

    static func verify(_ request: VerificationRequest) -> String {
        """
        Context: \(request.context)

        Phrase: "\(request.quote)"
        """
    }
}

// MARK: Guided generation

@Generable
nonisolated enum Person {
    case speaker, someoneElse

    var subject: CandidateSubject { self == .speaker ? .speaker : .someoneElse }
}

@Generable
nonisolated enum ActionStatus {
    case happened, didNotHappen, pastHabit, onlyImagined
}

@Generable
nonisolated struct ActionItem {
    @Guide(description: "Exact words from the section")
    var quote: String
    @Guide(description: "Who did it")
    var doer: Person
    var status: ActionStatus

    var candidate: CandidatePassage {
        let reality: CandidateReality = switch status {
        case .happened: .real
        case .didNotHappen: .negated
        case .pastHabit: .pastHabit
        case .onlyImagined: .hypothetical
        }
        return CandidatePassage(quote: quote, kind: .reportedAction, subject: doer.subject, reality: reality)
    }
}

@Generable
nonisolated struct ActionsOutput {
    @Guide(description: "Things the speaker actually did; often empty", .maximumCount(8))
    var actions: [ActionItem]
}

@Generable
nonisolated enum PlanStatus {
    case decided, considering, onlyImagined, ruledOut
}

@Generable
nonisolated struct PlanItem {
    @Guide(description: "Exact words from the section")
    var quote: String
    @Guide(description: "Whose plan it is")
    var owner: Person
    var status: PlanStatus

    var candidate: CandidatePassage {
        let kind: PassageKind = status == .decided ? .commitment : .intention
        let reality: CandidateReality = switch status {
        case .decided, .considering: .real
        case .onlyImagined: .hypothetical
        case .ruledOut: .negated
        }
        return CandidatePassage(quote: quote, kind: kind, subject: owner.subject, reality: reality)
    }
}

@Generable
nonisolated struct PlansOutput {
    @Guide(description: "Plans and things the speaker might do; often empty", .maximumCount(6))
    var plans: [PlanItem]
}

@Generable
nonisolated struct ObservationItem {
    @Guide(description: "Exact words from the section")
    var quote: String
}

@Generable
nonisolated struct ObservationsOutput {
    @Guide(description: "Up to three clear, concrete observations; often empty", .maximumCount(3))
    var observations: [ObservationItem]
}

@Generable
nonisolated enum ThemeKind {
    case person, projectOrActivity, areaOfLife
}

@Generable
nonisolated struct ThemeItem {
    var kind: ThemeKind
    @Guide(description: "The subject in one to three plain words")
    var name: String
    @Guide(description: "Exact words from the section that show this subject")
    var quote: String
}

@Generable
nonisolated struct ThemesOutput {
    @Guide(.maximumCount(3))
    var themes: [ThemeItem]
}

@Generable
nonisolated struct ThemesWithSummaryOutput {
    @Guide(.maximumCount(3))
    var themes: [ThemeItem]
    @Guide(description: "One or two plain sentences on what the section covered")
    var summary: String
}

// Rejections come first: the model leans toward early choices, and
// leaving a passage unlabeled is the safe mistake.
@Generable
nonisolated enum VerdictKind {
    case notReal, someoneElses, routineOrIncidental, feelingOrFact, ownPlanForLater, purposefulActionDone
}

@Generable
nonisolated struct Verdict {
    @Guide(description: """
    notReal: imagined or hypothetical, a past habit ("I used to"), a joke, or something that did not happen. \
    someoneElses: another person did it, said it or plans it. \
    routineOrIncidental: waking, sleeping, eating, commuting, saying a word, looking at something, a passing remark. \
    feelingOrFact: a feeling, a description, a fact or an opinion. \
    ownPlanForLater: the speaker's own plan or wish for the future, firm or tentative, including "I'm doing it on Saturday". \
    purposefulActionDone: the speaker says they themselves already did something they set out to do: a task, an errand, \
    a call or message, a purchase, a repair, a workout.
    """)
    var kind: VerdictKind
}
