import AVFoundation
import MediaPlayer
import Observation
import UnfoldKit

/// Plays one entry's audio with a progress bar, and lets the lock screen, Control Center,
/// the Dynamic Island and headphone buttons control it while it plays.
@Observable
final class PlayerController {
    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var loadError: String?

    private var player: AVAudioPlayer?
    private var progressTask: Task<Void, Never>?

    // Now Playing: only the entry's date and time are shown, never its words.
    @ObservationIgnored private var createdAt: Date?
    @ObservationIgnored private var nowPlayingActive = false
    @ObservationIgnored private var commandTargets: [(command: MPRemoteCommand, token: Any)] = []
    @ObservationIgnored private let finishDelegate = FinishDelegate()

    /// The controller that owns Now Playing. The system has one slot, so one owner at a time.
    private static weak var nowPlayingOwner: PlayerController?

    /// Recording takes over the audio session and has its own Live Activity.
    /// Playback stops first so the two never compete for the lock screen.
    static func recordingWillStart() {
        nowPlayingOwner?.stop()
    }

    func load(_ url: URL, createdAt: Date) {
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = finishDelegate
            finishDelegate.onFinish = { [weak self] in self?.finished() }
            player.prepareToPlay()
            self.player = player
            self.createdAt = createdAt
            duration = player.duration
            currentTime = 0
            loadError = nil
        } catch {
            loadError = "This recording can't be played."
        }
    }

    func togglePlay() {
        if player?.isPlaying == true { pause() } else { play() }
    }

    func play() {
        guard let player, !player.isPlaying else { return }
        // Playback uses the speaker, not the earpiece.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        guard player.play() else { return }
        isPlaying = true
        trackProgress()
        startNowPlaying()
    }

    func pause() {
        guard let player, player.isPlaying else { return }
        player.pause()
        isPlaying = false
        progressTask?.cancel()
        currentTime = player.currentTime
        publishNowPlaying()
    }

    func seek(to time: TimeInterval) {
        player?.currentTime = time
        currentTime = time
        publishNowPlaying()
    }

    /// Jumps back (negative) or forward, staying inside the recording.
    func skip(by delta: TimeInterval) {
        guard let player else { return }
        seek(to: NowPlayingInfo.skipTarget(from: player.currentTime, by: delta, duration: duration))
    }

    func stop() {
        player?.stop()
        isPlaying = false
        progressTask?.cancel()
        endNowPlaying()
    }

    private func finished() {
        isPlaying = false
        progressTask?.cancel()
        if let player { currentTime = player.currentTime }
        endNowPlaying()
    }

    private func trackProgress() {
        progressTask?.cancel()
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let player = self.player else { return }
                self.currentTime = player.currentTime
                if !player.isPlaying {
                    // Stopped by the system, for example a phone call. Keep the lock screen honest.
                    self.isPlaying = false
                    if player.currentTime == 0 { self.currentTime = 0 }
                    self.publishNowPlaying()
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    // MARK: Now Playing

    private func startNowPlaying() {
        Self.nowPlayingOwner = self
        nowPlayingActive = true
        registerCommands()
        publishNowPlaying()
    }

    /// The system extrapolates the position from the rate, so this only runs when
    /// something changes: play, pause, seek, interruption.
    private func publishNowPlaying() {
        guard nowPlayingActive, let createdAt else { return }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = NowPlayingInfo.dictionary(
            createdAt: createdAt,
            elapsed: player?.currentTime ?? currentTime,
            duration: duration,
            isPlaying: isPlaying
        )
        center.playbackState = isPlaying ? .playing : .paused
    }

    private func endNowPlaying() {
        nowPlayingActive = false
        unregisterCommands()
        // Only clear the shared slot if it is still ours.
        guard Self.nowPlayingOwner === self || Self.nowPlayingOwner == nil else { return }
        Self.nowPlayingOwner = nil
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = nil
        center.playbackState = .stopped
    }

    private func registerCommands() {
        guard commandTargets.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()

        func add(_ command: MPRemoteCommand, _ handler: @escaping @Sendable (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus) {
            command.isEnabled = true
            commandTargets.append((command, command.addTarget(handler: handler)))
        }

        // These run on whatever thread the system picks. They only hop to the main actor.
        add(center.playCommand) { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        add(center.pauseCommand) { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        add(center.togglePlayPauseCommand) { [weak self] _ in
            Task { @MainActor in self?.togglePlay() }
            return .success
        }
        let interval = NSNumber(value: NowPlayingInfo.skipInterval)
        center.skipBackwardCommand.preferredIntervals = [interval]
        center.skipForwardCommand.preferredIntervals = [interval]
        add(center.skipBackwardCommand) { [weak self] _ in
            Task { @MainActor in self?.skip(by: -NowPlayingInfo.skipInterval) }
            return .success
        }
        add(center.skipForwardCommand) { [weak self] _ in
            Task { @MainActor in self?.skip(by: NowPlayingInfo.skipInterval) }
            return .success
        }
        add(center.changePlaybackPositionCommand) { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let time = event.positionTime
            Task { @MainActor in self?.seek(to: time) }
            return .success
        }

        // One entry has no next or previous, so those buttons stay off.
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
    }

    private func unregisterCommands() {
        for (command, token) in commandTargets {
            command.removeTarget(token)
            command.isEnabled = false
        }
        commandTargets = []
    }
}

/// Tells the controller when the recording plays to its end.
private final class FinishDelegate: NSObject, AVAudioPlayerDelegate {
    var onFinish: (@MainActor () -> Void)?

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.onFinish?() }
    }
}
