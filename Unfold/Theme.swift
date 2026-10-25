import SwiftUI
import UnfoldKit

/// Tide: mist and deep sea blue, soft peach for the one thing that matters,
/// sea glass washes for everything gentle. Calm, soft, approachable, safe.
enum Theme {
    static let background = Color(light: 0xEEF4F3, dark: 0x0E1E24)
    static let surface = Color(light: 0xFFFFFF, dark: 0x16282F)
    static let ink = Color(light: 0x15303A, dark: 0xE6F0EE)
    static let secondaryText = Color(light: 0x4F6A73, dark: 0x9DB4B9)
    /// Defined here rather than read from the asset catalog: `Color.accentColor`
    /// resolved to system blue at runtime even with the asset in place.
    static let accent = Color(light: 0x15303A, dark: 0x9FD3C7)
    /// The record button, the warmest thing on screen.
    static let peach = Color(light: 0xF4A48C, dark: 0xF2A08A)
    /// Text and icons on peach.
    static let onPeach = Color(light: 0x15303A, dark: 0x15303A)
    /// Soft fill for chips, highlights and the record halo.
    static let wash = Color(light: 0xD6EDE7, dark: 0x1F3B42)
    static let halo = Color(light: 0xC5E6DD, dark: 0x24444C)
    /// Problems (a failed step), muted rather than alarming.
    static let attention = Color(light: 0xA9542F, dark: 0xF4A48C)
    static let chip = wash

    /// One soft tint per label, behind quotes in the transcript. Ink on each
    /// stays above 9:1 in light and 4.8:1 in dark (WCAG AA asks for 4.5:1);
    /// the dark tints are as strong as that allows, to stand out from the card.
    static let observationTint = Color(light: 0xCDEBE2, dark: 0x2A7062)   // sea glass
    static let intentionTint = Color(light: 0xFAD9CB, dark: 0x8F5442)     // peach
    static let commitmentTint = Color(light: 0xC9DCEF, dark: 0x3A66A0)    // deep sea blue
    static let reportedActionTint = Color(light: 0xDCE2EA, dark: 0x6A5CA6) // mist; soft lavender in dark
    /// Stronger versions of the same hues for the dot on each section heading.
    static let observationMark = Color(light: 0x2F8A76, dark: 0x5FBFA9)
    static let intentionMark = Color(light: 0xD2694A, dark: 0xF2A08A)
    static let commitmentMark = Color(light: 0x3C78B4, dark: 0x6FA6DE)
    static let reportedActionMark = Color(light: 0x6B7F8E, dark: 0xB3A8E6)

    /// Rounded navigation titles to match the headlines; body text stays SF Pro.
    static func styleNavigationBars() {
        let appearance = UINavigationBar.appearance()
        let ink = UIColor(Theme.ink)
        if let large = UIFont.preferredFont(forTextStyle: .largeTitle).fontDescriptor
            .withDesign(.rounded)?.withSymbolicTraits(.traitBold) {
            appearance.largeTitleTextAttributes = [.font: UIFont(descriptor: large, size: 0), .foregroundColor: ink]
        }
        if let inline = UIFont.preferredFont(forTextStyle: .headline).fontDescriptor.withDesign(.rounded) {
            appearance.titleTextAttributes = [.font: UIFont(descriptor: inline, size: 0), .foregroundColor: ink]
        }
    }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor(dynamicProvider: Self.provider(light: light, dark: dark)))
    }

    /// SwiftUI resolves colors on a background render thread during animations,
    /// so this closure must not be tied to the main actor.
    nonisolated private static func provider(light: UInt32, dark: UInt32) -> @Sendable (UITraitCollection) -> UIColor {
        { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        }
    }
}

extension TimeInterval {
    /// 0:42, 12:05, 1:02:10
    var clockString: String {
        let total = Int(self.rounded(.down))
        let hours = total / 3600, minutes = (total % 3600) / 60, seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }
}

extension EntryStatus {
    var label: String {
        switch self {
        case .recording: "Recording"
        case .saved: "Waiting to transcribe"
        case .transcribing: "Transcribing on this iPhone"
        case .transcribed: "Transcribed"
        case .failed: "Couldn't transcribe"
        case .interrupted: "Recording interrupted"
        }
    }

    var symbol: String {
        switch self {
        case .recording: "record.circle"
        case .saved: "clock"
        case .transcribing: "waveform"
        case .transcribed: "checkmark.circle"
        case .failed: "exclamationmark.circle"
        case .interrupted: "exclamationmark.triangle"
        }
    }

    var isProblem: Bool { self == .failed || self == .interrupted }
}

extension AnalysisStatus {
    var label: String {
        switch self {
        case .pending, .analyzing: "Organizing on this iPhone…"
        case .analyzed: "Organized"
        case .failed: "Couldn't organize"
        case .waitingForModel: "Waiting for on-device AI"
        }
    }

    var symbol: String {
        switch self {
        case .pending, .analyzing: "sparkles"
        case .analyzed: "checkmark.circle"
        case .failed: "exclamationmark.circle"
        case .waitingForModel: "clock"
        }
    }

    var isWorking: Bool { self == .pending || self == .analyzing }
}

extension SummaryStatus {
    var label: String {
        switch self {
        case .pending, .summarizing: "Summarizing on this iPhone…"
        case .summarized: "Summarized"
        case .failed: "Couldn't summarize"
        case .waitingForModel: "Waiting for on-device AI"
        }
    }

    var symbol: String {
        switch self {
        case .pending, .summarizing: "sparkles"
        case .summarized: "checkmark.circle"
        case .failed: "exclamationmark.circle"
        case .waitingForModel: "clock"
        }
    }

    var isWorking: Bool { self == .pending || self == .summarizing }
}

extension PassageKind {
    /// Section headings on the entry page, in the order they are shown.
    /// These names are Unfold's core vocabulary; keep them.
    var heading: String {
        switch self {
        case .observation: "Observations"
        case .intention: "Intentions"
        case .commitment: "Commitments"
        case .reportedAction: "Reported actions"
        }
    }

    /// Soft background for this label's quotes in the transcript.
    var tint: Color {
        switch self {
        case .observation: Theme.observationTint
        case .intention: Theme.intentionTint
        case .commitment: Theme.commitmentTint
        case .reportedAction: Theme.reportedActionTint
        }
    }

    /// The dot on this label's section heading, the key to the tints.
    var mark: Color {
        switch self {
        case .observation: Theme.observationMark
        case .intention: Theme.intentionMark
        case .commitment: Theme.commitmentMark
        case .reportedAction: Theme.reportedActionMark
        }
    }
}
