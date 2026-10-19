import SwiftUI
import UnfoldKit

/// A quiet palette: warm paper, deep green, one warm accent for recording.
enum Theme {
    static let background = Color(light: 0xF5F2EC, dark: 0x111513)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1B201E)
    static let accent = Color.accentColor
    static let recording = Color(light: 0xC07A34, dark: 0xD9A060)
    static let secondaryText = Color.secondary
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
