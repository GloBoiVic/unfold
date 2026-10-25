import ActivityKit
import AppIntents
import Foundation

/// What the lock screen and Dynamic Island show while Unfold records.
/// Compiled into both the app and the widget extension. ActivityKit encodes
/// and decodes this off the main thread, so it isn't tied to the main actor.
nonisolated struct RecordingActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        /// When the take would have started had it never paused, so a system
        /// timer counting from here shows the recorded length without updates.
        var timerStart: Date
        /// Set while paused; the timer freezes at this moment.
        var pausedAt: Date?

        var isPaused: Bool { pausedAt != nil }
    }
}

/// The Stop button in the Live Activity. iOS runs it inside the app, which
/// stops and saves exactly like the in-app stop button.
nonisolated struct StopRecordingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop and save recording"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult {
        await RecordingCommands.stop()
        return .result()
    }
}

/// Set by the app's recording controller. Nil in the widget extension,
/// which never runs the intent itself.
@MainActor
enum RecordingCommands {
    static var onStop: (() -> Void)?

    static func stop() { onStop?() }
}
