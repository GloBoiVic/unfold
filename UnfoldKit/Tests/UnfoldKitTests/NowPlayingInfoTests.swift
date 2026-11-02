import Foundation
import MediaPlayer
import Testing
@testable import UnfoldKit

@Suite("Lock screen playback info")
struct NowPlayingInfoTests {
    private let utc = TimeZone(identifier: "UTC")!
    private let australian = Locale(identifier: "en_AU")
    /// Saturday, October 24, 2026, 14:32:07 UTC.
    private let recordedAt = Date(timeIntervalSince1970: 1_792_852_327)

    private func info(elapsed: TimeInterval = 30, duration: TimeInterval = 192, isPlaying: Bool = true) -> [String: Any] {
        NowPlayingInfo.dictionary(
            createdAt: recordedAt, elapsed: elapsed, duration: duration,
            isPlaying: isPlaying, locale: australian, timeZone: utc
        )
    }

    /// Newer system text uses a narrow no-break space before "pm"; compare with a plain one.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    @Test("The name is Unfold and the second line is the recording's day and time")
    func titleAndSubtitle() {
        let dictionary = info()
        #expect(dictionary[MPMediaItemPropertyTitle] as? String == "Unfold")
        let subtitle = plain(dictionary[MPMediaItemPropertyArtist] as? String ?? "")
        #expect(subtitle == "Sat 24 Oct, 2:32 pm")
    }

    @Test("The time is shown in the zone the entry is read in")
    func timeZone() {
        let sydney = TimeZone(identifier: "Australia/Sydney")!
        let text = plain(NowPlayingInfo.subtitle(createdAt: recordedAt, locale: australian, timeZone: sydney))
        #expect(text == "Sun 25 Oct, 1:32 am")
    }

    @Test("Nothing but the recording time and playback state is exposed, and no artwork")
    func onlyAllowedKeys() {
        let allowed: Set<String> = [
            MPMediaItemPropertyTitle, MPMediaItemPropertyArtist, MPMediaItemPropertyPlaybackDuration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime, MPNowPlayingInfoPropertyPlaybackRate,
            MPNowPlayingInfoPropertyDefaultPlaybackRate, MPNowPlayingInfoPropertyMediaType,
            MPNowPlayingInfoPropertyIsLiveStream,
        ]
        #expect(Set(info().keys) == allowed)
        #expect(info()[MPMediaItemPropertyArtwork] == nil)
    }

    @Test("Playing runs at normal speed and paused stands still")
    func rate() {
        #expect(info(isPlaying: true)[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 1)
        #expect(info(isPlaying: false)[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 0)
    }

    @Test("Elapsed time and duration follow the player")
    func elapsedAndDuration() {
        let dictionary = info(elapsed: 61.5, duration: 192)
        #expect(dictionary[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double == 61.5)
        #expect(dictionary[MPMediaItemPropertyPlaybackDuration] as? Double == 192)
    }

    @Test("Elapsed time never goes below zero or past the end")
    func elapsedIsClamped() {
        #expect(info(elapsed: -3)[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double == 0)
        #expect(info(elapsed: 500, duration: 192)[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double == 192)
    }

    @Test("Skipping moves 15 seconds and stops at the start and the end")
    func skipping() {
        #expect(NowPlayingInfo.skipInterval == 15)
        #expect(NowPlayingInfo.skipTarget(from: 40, by: 15, duration: 192) == 55)
        #expect(NowPlayingInfo.skipTarget(from: 40, by: -15, duration: 192) == 25)
        #expect(NowPlayingInfo.skipTarget(from: 5, by: -15, duration: 192) == 0)
        #expect(NowPlayingInfo.skipTarget(from: 185, by: 15, duration: 192) == 192)
    }
}
