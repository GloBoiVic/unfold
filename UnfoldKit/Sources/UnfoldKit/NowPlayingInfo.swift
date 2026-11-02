import Foundation
import MediaPlayer

/// What the lock screen, Control Center and Dynamic Island show while an entry plays.
/// Only the recording time goes in. Never any transcript or summary text, because
/// anyone holding the phone can read the lock screen.
nonisolated public enum NowPlayingInfo {
    /// How far the skip buttons and headphone gestures jump.
    public static let skipInterval: TimeInterval = 15

    public static let title = "Unfold"

    /// "Sat 1 Nov, 7:55 am" in the person's own language and region.
    public static func subtitle(createdAt: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        // Weekday and date joined by a space, so it reads "Sat 1 Nov" rather than "Sat, 1 Nov".
        let weekday = createdAt.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.abbreviated))
        let date = createdAt.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).day().month(.abbreviated))
        let time = createdAt.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone))
        return "\(weekday) \(date), \(time)"
    }

    /// The dictionary for `MPNowPlayingInfoCenter`. The system extrapolates elapsed time from
    /// the rate, so this is set on play, pause, seek and the end of playback, not every tick.
    public static func dictionary(
        createdAt: Date,
        elapsed: TimeInterval,
        duration: TimeInterval,
        isPlaying: Bool,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> [String: Any] {
        let length = max(0, duration)
        return [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: subtitle(createdAt: createdAt, locale: locale, timeZone: timeZone),
            MPMediaItemPropertyPlaybackDuration: length,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: min(max(0, elapsed), length),
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyIsLiveStream: false,
        ]
    }

    /// Where a skip lands: never before the start or past the end.
    public static func skipTarget(from time: TimeInterval, by delta: TimeInterval, duration: TimeInterval) -> TimeInterval {
        min(max(0, time + delta), max(0, duration))
    }
}
