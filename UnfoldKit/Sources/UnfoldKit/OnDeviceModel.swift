import Foundation
import FoundationModels

/// Whether the on-device model can run right now.
nonisolated public enum ModelAvailability: Equatable, Sendable {
    case available
    /// A plain-language reason, shown to the person.
    case unavailable(String)
}

/// Errors from the on-device model, in terms the summary step can act on.
nonisolated public enum ModelError: LocalizedError, Equatable {
    /// The model's safety guardrails declined this text. Retrying won't help.
    case declined
    /// The text didn't fit in the model's context. Split it and try again.
    case sectionTooLong
    /// The model went away mid-run (turned off, or assets removed).
    case modelUnavailable(String)
    /// The model is busy or the app is in the background. Try again later.
    case busy

    public var errorDescription: String? {
        switch self {
        case .declined: "The on-device model declined to process this text."
        case .sectionTooLong: "This part of the entry was too long for the on-device model."
        case .modelUnavailable(let reason): reason
        case .busy: "The on-device model is busy. Unfold will try again shortly."
        }
    }
}

/// Apple's on-device system model. There is no cloud model and no fallback.
enum OnDeviceModel {
    /// `purpose` finishes "so Unfold can …", for example "summarize entries".
    static func availability(of model: SystemLanguageModel, purpose: String) -> ModelAvailability {
        switch model.availability {
        case .available:
            .available
        case .unavailable(.deviceNotEligible):
            .unavailable("This iPhone doesn't support Apple Intelligence, which Unfold uses to \(purpose) on device.")
        case .unavailable(.appleIntelligenceNotEnabled):
            .unavailable("Turn on Apple Intelligence in Settings so Unfold can \(purpose) on this iPhone.")
        case .unavailable(.modelNotReady):
            .unavailable("Apple's on-device model is still getting ready. Unfold will \(purpose) when it is.")
        case .unavailable:
            .unavailable("Apple's on-device model isn't available right now.")
        }
    }

    /// Greedy decoding so the same entry is summarized the same way each time.
    static let options = GenerationOptions(samplingMode: .greedy)

    static func translate(_ error: any Error) -> any Error {
        if #available(iOS 27, macOS 27, *) {
            if let error = error as? LanguageModelError {
                switch error {
                case .guardrailViolation, .refusal: return ModelError.declined
                case .contextSizeExceeded: return ModelError.sectionTooLong
                case .rateLimited: return ModelError.busy
                default: return error
                }
            }
            if let error = error as? SystemLanguageModel.Error, case .assetsUnavailable = error {
                return ModelError.modelUnavailable("Apple's on-device model isn't available right now.")
            }
        }
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation, .refusal: return ModelError.declined
            case .exceededContextWindowSize: return ModelError.sectionTooLong
            case .rateLimited, .concurrentRequests: return ModelError.busy
            case .assetsUnavailable: return ModelError.modelUnavailable("Apple's on-device model isn't available right now.")
            default: return error
            }
        }
        return error
    }
}
