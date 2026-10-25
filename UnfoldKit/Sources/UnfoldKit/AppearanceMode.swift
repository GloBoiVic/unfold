import Foundation

/// Which look Unfold uses. `system` follows the iPhone; the other two override it.
public enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    public static let storageKey = "appearance"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// Anything unreadable in storage falls back to following the iPhone.
    public init(stored: String) {
        self = AppearanceMode(rawValue: stored) ?? .system
    }
}
